with Storage;
with Ada.Containers.Vectors;
with Ada.Exceptions;
with Ada.Characters.Conversions;
with Ada.Strings.Wide_Wide_Unbounded;
with Commands; use Commands;

package body Editor is
   package U renames Ada.Strings.Wide_Wide_Unbounded;
   function Wide (T : String) return Wide_Wide_String
   renames Ada.Characters.Conversions.To_Wide_Wide_String;
   function Value (T : U.Unbounded_Wide_Wide_String) return Wide_Wide_String
   renames U.To_Wide_Wide_String;
   function Hold (T : Wide_Wide_String) return U.Unbounded_Wide_Wide_String
   renames U.To_Unbounded_Wide_Wide_String;

   type Snapshot is record
      Data : U.Unbounded_Wide_Wide_String;
      Sel  : Selection;
      Id   : Natural;
   end record;
   package Histories is new Ada.Containers.Vectors (Positive, Snapshot);
   Past, Future                       : Histories.Vector;
   Saved, Serial                      : Natural := 0;
   Need_Copy                          : Boolean := False;
   Goal                               : Position := 1;
   Insert_Start                       : Selection;
   Group_Open                         : Boolean := False;
   Register, Pattern, Prompt, Message : U.Unbounded_Wide_Wide_String;
   Count                              : Length := 0;
   Pasting, Too_Long                  : Boolean := False;
   Pasted                             : U.Unbounded_Wide_Wide_String;
   type Prefix is (None, Go, Replacing);
   Waiting                            : Prefix := None;
   Found                              : Storage.Recovery;
   use type Storage.Recovery;

   function Modified return Boolean
   is (Saved /= Revision);
   function Pending return Boolean
   is (Need_Copy);
   function Status return Wide_Wide_String
   is (case Current is
         when Recovering   =>
           (if Found = Storage.Changed then "Disk changed! " else "")
           & "Recovery: [r] restore  [d] discard  [q] quit",
         when Command_Line => ":" & Value (Prompt) & "_",
         when Searching    => "/" & Value (Prompt) & "_",
         when others       =>
           (if Count = 0 then "" else Wide (Count'Image))
           & (case Waiting is
                when Go        => "g",
                when Replacing => "r",
                when None      => Value (Message)));

   procedure Open (Path : String) is
   begin
      Storage.Open (Path, B, N, Found);
      if Found /= Storage.None then
         Current := Recovering;
      end if;
   end Open;

   procedure Checkpoint is
   begin
      if not Need_Copy then
         return;
      end if;
      if Modified then
         Storage.Snapshot (B, N, S);
      else
         Storage.Discard;
      end if;
      Need_Copy := False;
   end Checkpoint;

   procedure Focus (P : Position) is
   begin
      S := (P, P);
      Goal := P - Start (B, P) + 1;
   end Focus;

   procedure Push (Stack : in out Histories.Vector; Sel : Selection) is
      function Total return Natural is
         Size : Natural := 0;
      begin
         for X of Stack loop
            Size := Size + U.Length (X.Data);
         end loop;
         return Size;
      end Total;
   begin
      --  Retain at most 128 snapshots and 16 MiB of text per stack.
      Stack.Append (Snapshot'(Hold (B (1 .. N)), Sel, Revision));
      while Stack.Last_Index > 128 or else Total > 16 * Max loop
         Stack.Delete_First;
      end loop;
   end Push;

   procedure Mark is
   begin
      Serial := Serial + 1;
      Revision := Serial;
      Need_Copy := True;
      Future.Clear;
   end Mark;

   procedure Travel (Src, Dst : in out Histories.Vector) is
   begin
      if Src.Is_Empty then
         Message := Hold ("No more history");
         return;
      end if;
      Push (Dst, S);
      declare
         Snap : constant Snapshot := Src.Last_Element;
      begin
         N := U.Length (Snap.Data);
         B (1 .. N) := Value (Snap.Data);
         S := Snap.Sel;
         Revision := Snap.Id;
         Goal := S.Head - Start (B, S.Head) + 1;
         Need_Copy := True;
      end;
      Src.Delete_Last;
      Current := Normal;
   end Travel;

   procedure Act (Op : Action; Glyph : Wide_Wide_Character := ' ') is
      Linewise  : constant Boolean :=
        U.Length (Register) > 0
        and then U.Element (Register, U.Length (Register)) = LF;
      R         : constant Splice := Plan (B, N, S, Op, Linewise);
      Indent    : Wide_Wide_String renames
        B (R.Indent_From .. R.Indent_From + R.Indent_Count - 1);
      Add_Break : constant Boolean :=
        Op = Paste_After
        and then Linewise
        and then R.From > N
        and then N > 0
        and then B (N) /= LF;
      function Content return Wide_Wide_String is
      begin
         case Op is
            when Open_Above                 =>
               return Indent & LF;

            when Open_Below | New_Line      =>
               return LF & Indent;

            when Paste_Before | Paste_After =>
               if Add_Break then
                  return LF & Value (Register);
               end if;
               return Value (Register);

            when Substitute                 =>
               return [1 .. R.Stop - R.From => Glyph];

            when Type_Char                  =>
               if Pasting then
                  return Value (Pasted);
               end if;
               return [1 => Glyph];

            when others                     =>
               return "";
         end case;
      end Content;
      Item      : constant Wide_Wide_String := Content;
      Accepted  : Boolean;
      Changed   : constant Boolean := R.From < R.Stop or Item'Length > 0;
      Entering  : constant Boolean :=
        Op in Insert | Append | Change | Open_Above | Open_Below;
   begin
      if Item'Length > Max - (N - (R.Stop - R.From)) then
         Message := Hold ("Buffer full");
         return;
      end if;
      if Entering then
         Insert_Start := S;
      end if;
      if Changed then
         if not Group_Open then
            Push (Past, (if Current = Inserting then Insert_Start else S));
         end if;
         if Op in Change | Cut then
            Register := Hold (B (R.From .. R.Stop - 1));
         end if;
         Replace (B, N, R.From, R.Stop, Item, Accepted);
         if not Accepted then
            raise Program_Error;
         end if;
         Mark;
         Group_Open := Entering or Current = Inserting;
      end if;
      if Entering then
         Current := Inserting;
      elsif Current = Selecting then
         Current := Normal;
      end if;
      S := After (Op, R.From, Item'Length, Add_Break);
      Goal := S.Head - Start (B, S.Head) + 1;
   end Act;

   procedure Search (Backward : Boolean) is
      P : Natural;
   begin
      if U.Length (Pattern) = 0 then
         return;
      end if;
      P := Find (B, N, First (S), Value (Pattern), Backward);
      if P = 0 then
         Message := Hold ("No match");
      else
         Focus (P + U.Length (Pattern) - 1);
         S.Anchor := P;
      end if;
   end Search;

   procedure Submit (Quit : out Boolean) is
      Cmd : constant Wide_Wide_String := Value (Prompt);
   begin
      Quit := False;
      if Current = Searching then
         Current := Normal;
         if Cmd /= "" then
            Pattern := Prompt;
         end if;
         Search (False);
         return;
      end if;
      Current := Normal;
      if Cmd = "q!" then
         Storage.Discard;
         Need_Copy := False;
         Quit := True;
      elsif Cmd = "stash" then
         --  Leave a recoverable draft, including after a save conflict.
         if Modified then
            Storage.Snapshot (B, N, S);
         else
            Storage.Discard;
         end if;
         Need_Copy := False;
         Quit := True;
      elsif Cmd = "q" then
         Quit := not Modified;
         if not Quit then
            Message := Hold ("Unsaved changes: :w to save or :q! to discard");
         end if;
      elsif Cmd = "w" or Cmd = "wq" then
         Storage.Save (B, N);
         Saved := Revision;
         Need_Copy := True;
         Checkpoint;
         Message := Hold ("Written");
         Quit := Cmd = "wq";
      else
         Message := Hold ("Commands: :w  :q  :wq  :q!  :stash");
      end if;
   exception
      when E : Storage.File_Error =>
         Message := Hold (Wide (Ada.Exceptions.Exception_Message (E)));
   end Submit;

   procedure Cancel is
   begin
      Current := Normal;
      Group_Open := False;
      Waiting := None;
      Count := 0;
   end Cancel;

   procedure Handle (Key : Tui.Input.Key_Event; Quit : out Boolean) is
      package K renames Tui.Input;
      use type K.Key_Kind;
      C      : constant Wide_Wide_Character :=
        Wide_Wide_Character'Val (Key.Code);
      Repeat : constant Positive := Integer'Max (1, Count);
      procedure Navigate (How : Motion) is
      begin
         Move (B, N, S, Goal, How, Current = Selecting, Repeat);
      end Navigate;
   begin
      Quit := False;
      Message := Hold ("");
      --  Treat each bracketed paste as a single bounded insertion. Never
      --  feed its contents to commands or to the recovery confirmation.
      if Key.Kind = K.Paste_Start then
         Pasting := True;
         Too_Long := False;
         Pasted := Hold ("");
         return;
      elsif Pasting then
         if Key.Kind = K.Paste_End then
            if Too_Long then
               Message := Hold ("Paste too large");
            elsif Current in Normal | Selecting | Inserting then
               if Current /= Inserting then
                  Cancel;
               end if;
               Act (Type_Char);
            elsif Current = Searching and then U.Length (Pasted) <= 256 then
               Prompt := Pasted;
            end if;
            Pasting := False;
            Pasted := Hold ("");
         elsif U.Length (Pasted) = Max then
            Too_Long := True;
         elsif Key.Kind = K.Char and not Key.Mods.Ctrl then
            U.Append (Pasted, C);
         elsif Key.Kind = K.Enter then
            U.Append (Pasted, LF);
         elsif Key.Kind = K.Tab then
            U.Append (Pasted, HT);
         end if;
         return;
      end if;
      if Current = Recovering then
         if Key.Kind /= K.Char then
            return;
         end if;
         case C is
            when 'r'    =>
               Push (Past, S);
               Storage.Restore (B, N, S);
               Mark;
               Goal := S.Head - Start (B, S.Head) + 1;
               Current := Normal;
               Message := Hold ("Recovered. Undo with u, save with :w");

            when 'd'    =>
               Storage.Discard;
               Current := Normal;

            when 'q'    =>
               Quit := True;

            when others =>
               null;
         end case;
         return;
      end if;
      --  An Escape immediately followed by a printable key is reported
      --  as Alt+key by the terminal decoder.
      if Key.Mods.Alt or Key.Kind = K.Escape then
         Cancel;
      end if;
      if Key.Kind = K.Escape or Key.Mods.Ctrl then
         return;
      end if;
      if Current in Command_Line | Searching then
         case Key.Kind is
            when K.Enter     =>
               Submit (Quit);

            when K.Backspace =>
               if U.Length (Prompt) = 0 then
                  Cancel;
               else
                  U.Delete (Prompt, U.Length (Prompt), U.Length (Prompt));
               end if;

            when K.Char      =>
               if U.Length (Prompt) < 256 then
                  U.Append (Prompt, C);
               end if;

            when others      =>
               null;
         end case;
         return;
      end if;
      if Current = Inserting then
         case Key.Kind is
            when K.Char      =>
               Act (Type_Char, C);

            when K.Tab       =>
               Act (Type_Char, HT);

            when K.Enter     =>
               Act (New_Line);

            when K.Backspace =>
               Act (Erase_Left);

            when K.Delete    =>
               Act (Erase_Right);

            when others      =>
               null;
         end case;
      end if;
      if Waiting = Replacing then
         Waiting := None;
         Count := 0;
         if Key.Kind = K.Char then
            Act (Substitute, C);
         elsif Key.Kind = K.Enter then
            Act (Substitute, LF);
         end if;
         return;
      end if;
      if Current /= Inserting and Key.Kind = K.Char and C in '0' .. '9' then
         Count :=
           Integer'Min (Max, Count * 10 + Wide_Wide_Character'Pos (C) - 48);
         return;
      end if;
      Count := 0;
      if Waiting = Go then
         Waiting := None;
         case C is
            when 'g'    =>
               Navigate (Top);

            when 'e'    =>
               Navigate (Bottom);

            when 'h'    =>
               Navigate (Home);

            when 'l'    =>
               Navigate (Line_End);

            when others =>
               null;
         end case;
         return;
      end if;
      case Key.Kind is
         when K.Left    =>
            Navigate (Left);

         when K.Right   =>
            Navigate (Right);

         when K.Up      =>
            Navigate (Up);

         when K.Down    =>
            Navigate (Down);

         when K.Home    =>
            Navigate (Home);

         when K.End_Key =>
            Navigate (Line_End);

         when K.Char    =>
            if Current = Inserting then
               return;
            end if;
            case C is
               when 'h'       =>
                  Navigate (Left);

               when 'j'       =>
                  Navigate (Down);

               when 'k'       =>
                  Navigate (Up);

               when 'l'       =>
                  Navigate (Right);

               when 'w'       =>
                  Navigate (Next_Word);

               when 'b'       =>
                  Navigate (Previous_Word);

               when 'e'       =>
                  Navigate (Word_End);

               when 'x'       =>
                  Navigate (Whole_Line);

               when '%'       =>
                  Navigate (All_Text);

               when 'g'       =>
                  Waiting := Go;
                  Count := (if Repeat = 1 then 0 else Repeat);

               when 'r'       =>
                  Waiting := Replacing;

               when 'v'       =>
                  Current :=
                    (if Current = Selecting then Normal else Selecting);

               when ';'       =>
                  Focus (S.Head);
                  Current := Normal;

               when 'I'       =>
                  Navigate (Home);
                  Act (Insert);

               when 'A'       =>
                  Navigate (Line_End);
                  Act (Insert);

               when 'i'       =>
                  Act (Insert);

               when 'a'       =>
                  Act (Append);

               when 'o'       =>
                  Act (Open_Below);

               when 'O'       =>
                  Act (Open_Above);

               when 'd'       =>
                  Act (Cut);

               when 'c'       =>
                  Act (Change);

               when 'y'       =>
                  Register :=
                    Hold (B (First (S) .. Integer'Min (Last (S), N)));
                  Message :=
                    Hold ("Yanked" & Wide (U.Length (Register)'Image));
                  Current := Normal;

               when 'p'       =>
                  Act (Paste_After);

               when 'P'       =>
                  Act (Paste_Before);

               when 'u'       =>
                  Travel (Past, Future);

               when 'U'       =>
                  Travel (Future, Past);

               when 'n' | 'N' =>
                  Search (C = 'N');

               when ':' | '/' =>
                  Current := (if C = ':' then Command_Line else Searching);
                  Prompt := Hold ("");

               when others    =>
                  null;
            end case;

         when others    =>
            null;
      end case;
   end Handle;
end Editor;
