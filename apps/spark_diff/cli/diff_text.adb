with Text_Lines;
with Unified_Rows;
with Unified_Syntax;

package body Diff_Text is
   use Ada.Strings.Unbounded;
   use Spark_Diffs;

   procedure Intern
     (Text : String; Symbols : in out Dictionary; Result : out Sequence_Access)
   is
      Before : Natural := 0;
   begin
      Result := new Sequence (1 .. Text_Lines.Line_Count (Text));
      for I in Result'Range loop
         declare
            Last     : constant Positive := Text_Lines.Next_End (Text, Before);
            Key      : String renames Text (Before + 1 .. Last);
            Position : constant Id_Maps.Cursor := Symbols.Ids.Find (Key);
         begin
            if Id_Maps.Has_Element (Position) then
               Result (I) := Id_Maps.Element (Position);
            else
               Symbols.Values.Append (To_Unbounded_String (Key));
               Result (I) := Symbols.Values.Last_Index;
               Symbols.Ids.Insert (Key, Result (I));
            end if;
            Before := Last;
         end;
      end loop;
   end Intern;

   function Proposal
     (S                    : Script;
      Symbols              : Dictionary;
      Old_Label, New_Label : String;
      Context              : Natural) return String
   is
      Output    : Unbounded_String;
      Too_Large : exception;
      procedure Emit (Bytes : String) is
      begin
         if Bytes'Length > Unified_Syntax.Max_Input - Length (Output) then
            raise Too_Large;
         end if;
         Append (Output, Bytes);
      end Emit;

      function Header_Name (Label : String) return String is
         Quoted : Unbounded_String := To_Unbounded_String ("""");
      begin
         if not (for some C of Label => C = '"' or else C = '\') then
            return Label;
         end if;
         for C of Label loop
            if C = '"' or else C = '\' then
               Append (Quoted, '\');
            end if;
            Append (Quoted, C);
         end loop;
         return To_String (Quoted) & '"';
      end Header_Name;

      procedure Line (E : Edit) is
         Bytes  : constant String := To_String (Symbols.Values (E.Value));
         Prefix : constant Character :=
           (case E.Kind is
              when Keep   => ' ',
              when Delete => '-',
              when Insert => '+');
      begin
         Emit (Unified_Rows.Record_Image (Prefix, Bytes));
      end Line;
      Cursor             : Positive := 1;
      First, Last, Scan  : Natural;
      Old_Size, New_Size : Natural;
      Headers            : Boolean := False;
   begin
      while Cursor <= S'Last loop
         if S (Cursor).Kind = Keep then
            Cursor := Cursor + 1;
         else
            if not Headers then
               -- A tab separates filenames from the (omitted) timestamp,
               -- allowing spaces in ordinary paths to be parsed by patch.
               Emit ("--- " & Header_Name (Old_Label) & ASCII.HT & ASCII.LF);
               Emit ("+++ " & Header_Name (New_Label) & ASCII.HT & ASCII.LF);
               Headers := True;
            end if;
            First :=
              Natural'Max (1, Cursor - Natural'Min (Context, Cursor - 1));
            Last := Natural'Min (S'Last, Cursor + Context);
            Scan := Cursor + 1;
            while Scan <= S'Last and then Scan <= Last + Context + 1 loop
               if S (Scan).Kind /= Keep then
                  Last := Natural'Min (S'Last, Scan + Context);
               end if;
               Scan := Scan + 1;
            end loop;
            Old_Size := Source_After (S (Last)) - S (First).Source;
            New_Size := Target_After (S (Last)) - S (First).Target;
            Emit
              (Unified_Syntax.Image
                 ((S (First).Source, Old_Size), (S (First).Target, New_Size))
               & ASCII.LF);
            for I in First .. Last loop
               Line (S (I));
            end loop;
            Cursor := Last + 1;
         end if;
      end loop;
      return To_String (Output);
   exception
      when Too_Large =>
         --  The proved replacement always fits the patch input bound.
         return "";
   end Proposal;
end Diff_Text;
