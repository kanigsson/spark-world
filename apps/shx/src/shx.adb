with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;
with Ada.Real_Time;    use Ada.Real_Time;
with Ada.Exceptions;
with Host;
with Storage;
with Tui.Input;
with Tui.Surface;      use Tui.Surface;
with Tui.Surface.Diff;
with Tui.Term.Input;
with Tui.Term.Output;
with Tui.Term.Mode;
with Tui.Term.Signals;

procedure Shx with SPARK_Mode => Off is
   package Input renames Tui.Term.Input;
   package Output renames Tui.Term.Output;
   package Signals renames Tui.Term.Signals;

   procedure Run (Name : String) is
      Term                  : Tui.Term.Mode.Session;
      Decoder               : Tui.Input.Decoder;
      Event                 : Tui.Input.Key_Event;
      Result                : Input.Read_Status;
      Failed, Quit, Redraw  : Boolean := False;
      Due                   : Time := Time_Last;
      use type Input.Read_Status;
      --  Limit terminal updates on e-ink without delaying input or drafts.
      Frame_Interval        : constant Time_Span := Milliseconds (80);
      Next_Frame, Batch_End : Time;
   begin
      if not Term.Active then
         raise Storage.File_Error with "requires a terminal";
      end if;
      Signals.Install;
      Term.Enable_Paste;
      Sizes :
      loop
         declare
            Size        : constant Tui.Term.Size := Tui.Term.Mode.Get_Size;
            Rows        : constant Row_Index :=
              Row_Index (Integer'Max (1, Integer'Min (120, Size.Rows)));
            Cols        : constant Col_Index :=
              Col_Index (Integer'Max (1, Integer'Min (300, Size.Cols)));
            Prev, Frame : Surface := Blank (Rows, Cols);
            Changes     : Diff.Change_Array (1 .. Diff.Cell_Count (Frame));
            Count       : Natural;
         begin
            Host.Paint (Frame, Name, Failed);
            Output.New_Frame;
            Output.Blit (Frame);
            Prev := Frame;
            Redraw := False;
            Next_Frame := Clock;
            loop
               exit Sizes when Signals.Quit_Requested;
               exit when Signals.Resize_Pending;
               --  A deferred frame stays pending through a timeout. Keep
               --  the normal 10 ms coalescing window for escape sequences.
               for I in 1 .. 512 loop
                  Input.Next
                    (Decoder, Event, Result, (if Redraw then 10 else 100));
                  exit Sizes when Result = Input.End_Of_Input;
                  exit when Result = Input.Timed_Out;
                  if I = 1 then
                     Batch_End :=
                       (if Redraw then Next_Frame else Clock + Frame_Interval);
                  end if;
                  Redraw := True;
                  Host.Handle (Event, Rows, Quit);
                  exit Sizes when Quit;
                  exit when Host.E_Ink and then Clock >= Batch_End;
               end loop;
               if not Host.Pending then
                  Due := Time_Last;
                  Failed := False;
               elsif Due = Time_Last then
                  Due := Clock + Milliseconds (500);
               elsif Clock >= Due then
                  Redraw := Redraw or Failed;
                  begin
                     Host.Checkpoint;
                     Failed := False;
                     Due := Time_Last;
                  exception
                     when Storage.File_Error =>
                        Redraw := True;
                        Failed := True;
                        Due := Clock + Seconds (2);
                  end;
               end if;
               if Redraw and then (not Host.E_Ink or else Clock >= Next_Frame)
               then
                  Redraw := False;
                  Host.Paint (Frame, Name, Failed);
                  Diff.Compute (Prev, Frame, Changes, Count);
                  if Count > 0 then
                     Output.Apply (Changes, Count, Frame);
                     Next_Frame := Clock + Frame_Interval;
                  end if;
                  Prev := Frame;
               end if;
            end loop;
         end;
      end loop Sizes;
      Host.Checkpoint;
   end Run;
begin
   if Argument_Count /= 1 or else Argument (1) = "--help" then
      Ada.Text_IO.Put_Line
        ("Usage: shx FILE   i insert   Esc normal   :w save   :q quit");
      if Argument_Count /= 1 then
         Set_Exit_Status (Failure);
      end if;
      return;
   end if;
   Host.Open (Argument (1));
   Run (Argument (1));
exception
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "shx: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (Failure);
end Shx;
