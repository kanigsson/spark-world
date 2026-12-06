with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Patch_Trees;
with Repo_Text;             use Repo_Text;
with Repo_Edits;
with Text_File_IO;
with Unified_Rows;
with Unified_Syntax;

package body Repo_Edit_IO is
   --  Quote Git path bytes so tabs, newlines and non-UTF-8 names survive
   --  both display and patch import.
   function Label (Prefix, Path : String) return String is
      Image : Unbounded_String := To_Unbounded_String ("""" & Prefix);
   begin
      for C of Path loop
         if C in '"' | '\' then
            Append (Image, '\');
            Append (Image, C);
         elsif C in ' ' .. '~' then
            Append (Image, C);
         else
            declare
               N : constant Natural := Character'Pos (C);
            begin
               Append (Image, '\');
               for K in reverse 0 .. 2 loop
                  Append
                    (Image,
                     Character'Val (Character'Pos ('0') + (N / (8**K)) mod 8));
               end loop;
            end;
         end if;
      end loop;
      return To_String (Image) & '"';
   end Label;

   function Proposal
     (Path, Old, Target : String; First, Stop : Offset) return String
   is
      Before               : constant Natural := Line_At (Old, First) - 1;
      Prefix               : constant Offset := Advance (Old, 0, Before);
      New_Stop             : constant Offset :=
        Target'Length - (Old'Length - Stop);
      --  A splice ending at a line boundary on both sides leaves the
      --  following line available as context in the preview.
      Old_End              : constant Offset :=
        (if (Stop = 0 or else Old (Stop) = ASCII.LF)
           and then (New_Stop = 0 or else Target (New_Stop) = ASCII.LF)
         then Stop
         else Advance (Old, Stop, 1));
      New_End              : constant Offset :=
        Target'Length - (Old'Length - Old_End);
      Start_Line           : constant Natural := Natural'Max (0, Before - 3);
      Start                : constant Offset := Advance (Old, 0, Start_Line);
      Finish               : constant Offset := Advance (Old, Old_End, 3);
      Old_Lines, New_Lines : Natural := 0;
      Rows                 : Unbounded_String;

      procedure Add
        (Tag : Unified_Rows.Tag; Text : String; From, Last : Offset)
      is
         Pos : Offset := From;
         E   : Offset;
      begin
         while Pos < Last loop
            E := Advance (Text, Pos, 1);
            Append
              (Rows, Unified_Rows.Record_Image (Tag, Text (Pos + 1 .. E)));
            if Tag /= '+' then
               Old_Lines := Old_Lines + 1;
            end if;
            if Tag /= '-' then
               New_Lines := New_Lines + 1;
            end if;
            Pos := E;
         end loop;
      end Add;
   begin
      if Old = Target then
         return "";
      end if;
      Add (' ', Old, Start, Prefix);
      Add ('-', Old, Prefix, Old_End);
      Add ('+', Target, Prefix, New_End);
      Add (' ', Old, Old_End, Finish);
      return
        "--- "
        & Label ("a/", Path)
        & ASCII.LF
        & "+++ "
        & Label ("b/", Path)
        & ASCII.LF
        & Unified_Syntax.Image
            ((Start_Line, Old_Lines), (Start_Line, New_Lines))
        & ASCII.LF
        & To_String (Rows);
   end Proposal;

   procedure Edit
     (Directory, Path, Old : String;
      First, Stop          : Offset;
      Replacement_File     : String;
      Apply                : Boolean)
   is
      Bytes : constant String :=
        Text_File_IO.Load (Replacement_File, Unified_Rows.Max_File);
   begin
      if not Repo_Edits.Editable (Old, First, Stop, Bytes) then
         raise Constraint_Error with "unsupported text edit or file too large";
      end if;
      declare
         Target : constant String := Replace (Old, First, Stop, Bytes);
      begin
         if Apply then
            Patch_Trees.Replace_If (Directory, Path, Old, Target);
         else
            declare
               Layout : constant String :=
                 Proposal (Path, Old, Target, First, Stop);
            begin
               Text_File_IO.Print
                 (Repo_Edits.Preview
                    (Old,
                     First,
                     Stop,
                     Bytes,
                     (if Layout'Length <= Unified_Syntax.Max_Input
                      then Layout
                      else "")));
            end;
         end if;
      end;
   end Edit;
end Repo_Edit_IO;
