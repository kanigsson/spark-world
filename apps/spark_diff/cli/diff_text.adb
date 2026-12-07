with Ada.Unchecked_Deallocation;
with Text_Lines;
with Line_Interning;
with Unified_Rows;
with Unified_Syntax;

package body Diff_Text is
   use Ada.Strings.Unbounded;
   use Spark_Diffs;

   procedure Intern_Pair
     (Old, New_Text : String;
      Symbols       : out Dictionary;
      A, B          : out Sequence_Access)
   is
      type Ends_Access is access Text_Lines.Boundaries;
      procedure Free_Ends is new
        Ada.Unchecked_Deallocation (Text_Lines.Boundaries, Ends_Access);
      procedure Free_Names is new
        Ada.Unchecked_Deallocation (Sequence, Sequence_Access);
      EA    : Ends_Access :=
        new Text_Lines.Boundaries (0 .. Text_Lines.Line_Count (Old));
      EB    : Ends_Access :=
        new Text_Lines.Boundaries (0 .. Text_Lines.Line_Count (New_Text));
      Names : Sequence_Access := new Sequence (1 .. EA'Last + EB'Last);
   begin
      Text_Lines.Split (Old, EA.all);
      Text_Lines.Split (New_Text, EB.all);
      Line_Interning.Intern (Old, New_Text, EA.all, EB.all, Names.all);
      A := new Sequence'(Names (1 .. EA'Last));
      B := new Sequence (1 .. EB'Last);
      for I in B'Range loop
         B (I) := Names (EA'Last + I);
      end loop;
      Symbols.Values.Clear;
      for I in 1 .. EA'Last loop
         Symbols.Values.Append
           (To_Unbounded_String (Old (EA (I - 1) + 1 .. EA (I))));
      end loop;
      for I in 1 .. EB'Last loop
         Symbols.Values.Append
           (To_Unbounded_String (New_Text (EB (I - 1) + 1 .. EB (I))));
      end loop;
      Free_Ends (EA);
      Free_Ends (EB);
      Free_Names (Names);
   end Intern_Pair;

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
