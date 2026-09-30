with Ada.Command_Line; use Ada.Command_Line;
with Ada.Strings.Fixed;
with Ada.Text_IO;      use Ada.Text_IO;
with Git_View_Model;   use Git_View_Model;
with Git_View_Repository;
with Git_View_Source;
with Tui.Text;

--  One synchronous frame, for any navigation state the arguments describe.
--  Each argument is KEY=VALUE; a key left out keeps the state's default.
--  The frame's fields come first, then its three documents.

procedure Explorer_Probe is
   package R renames Git_View_Repository;
   use type R.Row_Info_Ref;
   use type R.Landmark_Ref;
   V  : View_State;
   F  : R.Frame;
   Ok : Boolean;

   procedure Dump (Name : String; D : Tui.Text.Document) is
   begin
      Put_Line ("=== " & Name);
      for B of D.Bytes loop
         Put (Character'Val (B));
      end loop;
      New_Line;
   end Dump;

   function Trim (S : String) return String
   is (Ada.Strings.Fixed.Trim (S, Ada.Strings.Both));
begin
   for I in 1 .. Argument_Count loop
      declare
         Arg   : constant String := Argument (I);
         Equal : constant Natural := Ada.Strings.Fixed.Index (Arg, "=");
         Key   : constant String := Arg (Arg'First .. Equal - 1);
         Value : constant String := Arg (Equal + 1 .. Arg'Last);
      begin
         if Key = "snapshot" then
            V.Snapshot := To_Text (Value);
         elsif Key = "path" then
            --  The commit-message row identifies itself with a byte no path
            --  can contain, which no command line can carry: it is named by
            --  its label.
            V.Scope :=
              To_Text (if Value = Message_Label then Message_Row else Value);
         elsif Key = "kind" then
            V.Kind := Snapshot_Kind'Value (Value);
         elsif Key = "tree" then
            V.Visibility := Tree_Visibility'Value (Value);
         elsif Key = "base" then
            Mark_Base (V, To_Text (Value));
         elsif Key = "base_mode" then
            V.Base_Choice := Base_Mode'Value (Value);
         elsif Key = "search" then
            V.Repository_Search := To_Text (Value);
         elsif Key = "directory" then
            V.Directory := To_Text (Value);
         elsif Key = "follows" then
            V.Follows := Pane'Value (Value);
         elsif Key = "root" then
            Git_View_Source.Make_Revision (Value, V.History_Root, Ok);
         elsif Key = "side" then
            V.Side := Source_Side'Value (Value);
         elsif Key = "origin" then
            V.Cursor_Origin := To_Text (Value);
         elsif Key = "line" then
            V.Cursor_Line := Natural'Value (Value);
         elsif Key = "unfolded" then
            V.Unfolded := Boolean'Value (Value);
         elsif Key = "expand" then
            Expand (V, Natural'Value (Value));
         elsif Key = "blame" then
            V.Blame := Boolean'Value (Value);
         elsif Key = "trace" then
            V.Trace := Trace_Request'Value (Value);
         elsif Key = "range_origin" then
            V.Range_Origin := To_Text (Value);
         elsif Key = "range" then
            declare
               Dash : constant Natural := Ada.Strings.Fixed.Index (Value, "-");
            begin
               V.Range_First :=
                 Natural'Value (Value (Value'First .. Dash - 1));
               V.Range_Last := Natural'Value (Value (Dash + 1 .. Value'Last));
            end;
         elsif Key = "reseed" then
            V.Reseed := Boolean'Value (Value);
         else
            raise Program_Error with "unknown probe key " & Key;
         end if;
      end;
   end loop;
   R.Load (V, F);
   Put_Line ("snapshot=" & Image (F.Resolved_Snapshot));
   Put_Line ("base=" & Image (F.Resolved_Base));
   Put_Line ("scope=" & Image (F.Scope));
   Put_Line ("notice=" & Image (F.Notice));
   Put_Line
     ("landmarks="
      & Natural'Image (if F.Landmarks = null then 0 else F.Landmarks'Length));
   Put_Line ("cursor=" & Trim (F.Cursor_Row'Image));
   Put_Line ("opened=" & Trim (F.Opened_Fold'Image));
   Put_Line ("timeline=" & Image (F.Timeline_Row));
   Put_Line
     ("traced="
      & (if F.Traced
         then
           Image (F.Traced_Snapshot)
           & " "
           & Image (F.Traced_Scope)
           & ":"
           & Trim (F.Traced_Line'Image)
         else "no"));
   Put ("rows=");
   if F.Lines /= null then
      for Info of F.Lines.all loop
         Put
           ((case Info.Kind is
               when R.Plain_Row  => "P",
               when R.Target_Row => "T",
               when R.Base_Row   => "B",
               when R.Fold_Row   => "F")
            & Trim (Info.Line'Image)
            & " ");
      end loop;
   end if;
   New_Line;
   Dump ("history", F.History.all);
   Dump ("tree", F.Tree.all);
   Dump ("source", F.Source.all);
   R.Free (F);
end Explorer_Probe;
