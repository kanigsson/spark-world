with Diff_Text;
with Ada.Characters.Handling;
with Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Line_Bands;
with Line_Correspondence;
with Line_History;
with Line_Shortest_Scripts;
with Spark_Diffs; use Spark_Diffs;

--  X = 0 requests a report on all lines.
--  Visit consumes the rows of an all-lines query instead of printing
--  them. Last then returns the distance and S is unused.
--  For a single line, Witness = -1 requests all choices. Otherwise build
--  a shortest script mapping X to Witness (zero selects a deletion).

procedure Line_Query
  (A, B    : Sequence;
   X       : Natural;
   Witness : Integer;
   S       : in out Script;
   Last    : out Natural;
   Follow  : Boolean;
   Visit   :
     access procedure (I : Positive; Row : Line_Correspondence.Choices) :=
       null)
is
   use Line_Correspondence;

   type Choices_Ref is access Choices;
   procedure Free is new Ada.Unchecked_Deallocation (Choices, Choices_Ref);
   Buffer : Choices_Ref := new Choices (0 .. B'Length);
   procedure Run (Cut : out Choices) is
      Distance : Natural;

      --  Consecutive destinations or deletion gaps form inclusive ranges.
      procedure Print_Ranges (Row : Choices; Keeps : Boolean) is
         function Present (J : Count) return Boolean
         is (if Keeps then Row (J).Keep else Row (J).Delete);
         J     : Natural := Row'First;
         First : Natural;
      begin
         while J <= Row'Last loop
            if Present (J) then
               First := J;
               while J < Row'Last and then Present (J + 1) loop
                  J := J + 1;
               end loop;
               Ada.Text_IO.Put (First'Image);
               if First /= J then
                  declare
                     Last_Image : constant String := J'Image;
                  begin
                     Ada.Text_IO.Put ("-" & Last_Image (2 .. Last_Image'Last));
                  end;
               end if;
            end if;
            J := J + 1;
         end loop;
      end Print_Ranges;

      procedure Print_Row (I : Positive; Row : Choices) is
         Kind : constant Classification := Classify (Row);
      begin
         if Visit /= null then
            Visit (I, Row);
            return;
         end if;
         Ada.Text_IO.Put
           ("line"
            & I'Image
            & " "
            & Ada.Characters.Handling.To_Lower (Kind'Image));
         if Kind /= Deleted then
            Ada.Text_IO.Put (" keep");
            Print_Ranges (Row, True);
         end if;
         if Kind in Optional | Deleted then
            Ada.Text_IO.Put
              (if Kind = Optional then " delete after" else " after");
            Print_Ranges (Row, False);
         end if;
         Ada.Text_IO.New_Line;
      end Print_Row;

      type Band_Access is access Line_Bands.Band;
      type Table_Access is access Table;

      --  Each stdin row is one independent history query. Share the
      --  comparison, but never mix alternatives from different queries.
      procedure Follow_Rows
        (Dense : Table_Access := null; Narrow : Band_Access := null)
      is
         use Ada.Text_IO;
         subtype Positions is Line_History.History.Positions;
         type Set_Ref is access Positions;
         procedure Free is new Ada.Unchecked_Deallocation (Positions, Set_Ref);
         Active     : Set_Ref := new Positions (1 .. A'Length);
         Parents    : Set_Ref := new Positions (1 .. B'Length);
         Introduced : Boolean;

         procedure Parse (Text : String) is
            I   : Positive := Text'First;
            X   : Natural;
            Any : Boolean := False;
         begin
            Active.all := [others => False];
            while I <= Text'Last loop
               if Text (I) = ' ' then
                  I := I + 1;
               else
                  X := 0;
                  while I <= Text'Last and then Text (I) in '0' .. '9' loop
                     X :=
                       10
                       * X
                       + (Character'Pos (Text (I)) - Character'Pos ('0'));
                     I := I + 1;
                  end loop;
                  if X not in Active'Range then
                     raise Constraint_Error with "invalid --follow line";
                  end if;
                  Active (X) := True;
                  Any := True;
               end if;
            end loop;
            if not Any then
               raise Constraint_Error with "empty --follow query";
            end if;
         end Parse;
      begin
         loop
            begin
               Parse (Get_Line);
            exception
               when End_Error =>
                  exit;
            end;
            if Narrow /= null then
               Line_History.Banded.Advance
                 (Narrow.all, Active.all, Parents.all, Introduced);
            else
               Line_History.Dense.Advance
                 (Dense.all, Active.all, Parents.all, Introduced);
            end if;
            Put (if Introduced then "origin" else "keep");
            for J in Parents'Range loop
               if Parents (J) then
                  Put (J'Image);
               end if;
            end loop;
            New_Line;
         end loop;
         Free (Parents);
         Free (Active);
      end Follow_Rows;

      procedure Report_Band (Deletions, Insertions : Count) is
         procedure Free is new
           Ada.Unchecked_Deallocation (Line_Bands.Band, Band_Access);
         Map : Band_Access :=
           new Line_Bands.Band (0 .. A'Length, -Deletions .. Insertions);
      begin
         Line_Bands.Analyze_Band (A, B, Map.all);
         if Follow then
            Follow_Rows (Narrow => Map);
            Free (Map);
            return;
         end if;
         Distance := Deletions + Insertions;
         if Visit = null then
            Ada.Text_IO.Put_Line ("distance" & Distance'Image);
         end if;
         for I in 1 .. A'Length loop
            declare
               First       : constant Count := Integer'Max (0, I - Deletions);
               Last_Column : constant Count :=
                 Integer'Min (B'Length, I + Insertions);
            begin
               for J in First .. Last_Column loop
                  Cut (J) := Line_Bands.Get (Map.all, I, J);
               end loop;
               Print_Row (I, Cut (First .. Last_Column));
            end;
         end loop;
         Free (Map);
      exception
         when others =>
            Free (Map);
            raise;
      end Report_Band;

      procedure Report_All is
         procedure Free is new
           Ada.Unchecked_Deallocation (Table, Table_Access);
         Map : Table_Access;

         --  The narrow grid stores a prefix score as well as two flags.
         --  Spend at most the smaller of 256 MiB and the dense table size.
         Max_Cells             : constant := 2**30;
         Cell_Ratio            : constant Long_Long_Integer :=
           Line_Bands.Band'Component_Size / Table'Component_Size;
         Cells                 : constant Long_Long_Integer :=
           Long_Long_Integer (A'Length) * (B'Length + 1);
         Width                 : constant Natural :=
           Natural'Min
             (Line_Bands.Max_Distance + 1,
              Natural
                (Long_Long_Integer'Min (Cells, Max_Cells)
                 / Cell_Ratio
                 / (A'Length + 1)));
         Found                 : Boolean;
         Deletions, Insertions : Count;
      begin
         if abs (A'Length - B'Length) < Width then
            Line_Shortest_Scripts.Probe
              (A, B, Width - 1, Found, Deletions, Insertions);
            if Found then
               Report_Band (Deletions, Insertions);
               return;
            end if;
         end if;
         if Cells > Max_Cells then
            raise Diff_Text.Limit_Error
              with "--all-lines table exceeds 256 MiB, use --line N";
         end if;
         Map := new Table (1 .. A'Length, 0 .. B'Length);
         Analyze_All (A, B, Map.all, Distance);
         if Follow then
            Follow_Rows (Dense => Map);
            Free (Map);
            return;
         end if;
         if Visit = null then
            Ada.Text_IO.Put_Line ("distance" & Distance'Image);
         end if;
         for I in Map'Range (1) loop
            Read_Row (Map.all, I, Cut);
            Print_Row (I, Cut);
         end loop;
         Free (Map);
      exception
         when others =>
            Free (Map);
            raise;
      end Report_All;

      --  Independently solve the two rectangles on either side of the
      --  selected edge. Rebase both the suffix inputs and its script.
      procedure Reconstruct (J : Count) is
         Before  : constant Count := (if Witness = 0 then J else J - 1);
         type Seq_Ref is access Sequence;
         type Script_Ref is access Script;
         procedure Free is new Ada.Unchecked_Deallocation (Sequence, Seq_Ref);
         procedure Free is new Ada.Unchecked_Deallocation (Script, Script_Ref);
         Right_A : Seq_Ref := new Sequence (1 .. A'Last - X);
         Right_B : Seq_Ref := new Sequence (1 .. B'Last - J);
         Tail    : Script_Ref :=
           new Script (1 .. Right_A'Length + Right_B'Length);
         N       : Natural;
      begin
         Line_Shortest_Scripts.Optimal_Script
           (A (1 .. X - 1), B (1 .. Before), 0, S (1 .. X - 1 + Before), Last);
         Last := Last + 1;
         S (Last) :=
           ((if Witness = 0 then Delete else Keep), X - 1, Before, A (X));
         Right_A.all := A (X + 1 .. A'Last);
         Right_B.all := B (J + 1 .. B'Last);
         Line_Shortest_Scripts.Optimal_Script
           (Right_A.all, Right_B.all, 0, Tail.all, N);
         Free (Right_A);
         Free (Right_B);
         for E of Tail (1 .. N) loop
            Last := Last + 1;
            S (Last) := (E.Kind, E.Source + X, E.Target + J, E.Value);
         end loop;
         Free (Tail);
         if not Describes (A, B, S (1 .. Last))
           or else Edit_Cost (S (1 .. Last)) /= Distance
         then
            raise Program_Error with "invalid line correspondence witness";
         end if;
      end Reconstruct;
   begin
      if X = 0 then
         Report_All;
         Last := (if Visit = null then 0 else Distance);
         return;
      end if;
      Analyze (A, B, X, Cut, Distance);
      if Witness < 0 then
         Ada.Text_IO.Put_Line
           (Ada.Characters.Handling.To_Lower (Classify (Cut)'Image)
            & " distance"
            & Distance'Image);
         for K in Cut'Range loop
            if Cut (K).Keep then
               Ada.Text_IO.Put_Line ("keep" & K'Image);
            end if;
            if Cut (K).Delete then
               Ada.Text_IO.Put_Line ("delete after" & K'Image);
            end if;
         end loop;
         Last := 0;
         return;
      elsif Witness = 0 then
         for K in Cut'Range loop
            if Cut (K).Delete then
               Reconstruct (K);
               return;
            end if;
         end loop;
      elsif Witness in Cut'Range and then Cut (Witness).Keep then
         Reconstruct (Witness);
         return;
      end if;
      raise Constraint_Error with "no shortest script has that correspondence";
   end Run;

begin
   Run (Buffer.all);
   Free (Buffer);
exception
   when others =>
      Free (Buffer);
      raise;
end Line_Query;
