with Ada.Characters.Handling;
with Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Line_Correspondence;
with Line_Shortest_Scripts;
with Spark_Diffs; use Spark_Diffs;

--  X = 0 requests a report on all lines. For a single line,
--  Witness = -1 requests the complete set of choices. Otherwise build a
--  shortest script that maps X to Witness (zero selects a deletion).

procedure Line_Query
  (A, B    : Sequence;
   X       : Natural;
   Witness : Integer;
   S       : in out Script;
   Last    : out Natural)
is
   use Line_Correspondence;

   procedure Run is
      Cut      : Choices (0 .. B'Length);
      Distance : Natural;

      --  Consecutive destinations or deletion gaps form inclusive ranges.
      procedure Print_Ranges (Keeps : Boolean) is
         function Present (J : Count) return Boolean
         is (if Keeps then Cut (J).Keep else Cut (J).Delete);
         J     : Natural := 0;
         First : Natural;
      begin
         while J <= Cut'Last loop
            if Present (J) then
               First := J;
               while J < Cut'Last and then Present (J + 1) loop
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

      procedure Report_All is
         type Table_Access is access Table;
         procedure Free is new
           Ada.Unchecked_Deallocation (Table, Table_Access);
         Map  : Table_Access;
         Kind : Classification;
      begin
         --  Bound the quadratic allocation before touching the table.
         if Long_Long_Integer (A'Length) * (B'Length + 1) > 2**30 then
            raise Constraint_Error
              with "--all-lines table exceeds 256 MiB, use --line N";
         end if;
         Map := new Table (1 .. A'Length, 0 .. B'Length);
         Analyze_All (A, B, Map.all, Distance);
         Ada.Text_IO.Put_Line ("distance" & Distance'Image);
         for I in Map'Range (1) loop
            Read_Row (Map.all, I, Cut);
            Kind := Classify (Cut);
            Ada.Text_IO.Put
              ("line"
               & I'Image
               & " "
               & Ada.Characters.Handling.To_Lower (Kind'Image));
            if Kind /= Deleted then
               Ada.Text_IO.Put (" keep");
               Print_Ranges (True);
            end if;
            if Kind in Optional | Deleted then
               Ada.Text_IO.Put
                 (if Kind = Optional then " delete after" else " after");
               Print_Ranges (False);
            end if;
            Ada.Text_IO.New_Line;
         end loop;
         Free (Map);
      end Report_All;

      --  Independently solve the two rectangles on either side of the
      --  selected edge. Rebase both the suffix inputs and its script.
      procedure Reconstruct (J : Count) is
         Before  : constant Count := (if Witness = 0 then J else J - 1);
         Right_A : constant Sequence (1 .. A'Last - X) := A (X + 1 .. A'Last);
         Right_B : constant Sequence (1 .. B'Last - J) := B (J + 1 .. B'Last);
         Tail    : Script (1 .. Right_A'Length + Right_B'Length);
         N       : Natural;
      begin
         Line_Shortest_Scripts.Optimal_Script
           (A (1 .. X - 1), B (1 .. Before), 0, S (1 .. X - 1 + Before), Last);
         Last := Last + 1;
         S (Last) :=
           ((if Witness = 0 then Delete else Keep), X - 1, Before, A (X));
         Line_Shortest_Scripts.Optimal_Script (Right_A, Right_B, 0, Tail, N);
         for E of Tail (1 .. N) loop
            Last := Last + 1;
            S (Last) := (E.Kind, E.Source + X, E.Target + J, E.Value);
         end loop;
         if not Describes (A, B, S (1 .. Last))
           or else Edit_Cost (S (1 .. Last)) /= Distance
         then
            raise Program_Error with "invalid line correspondence witness";
         end if;
      end Reconstruct;
   begin
      if X = 0 then
         Report_All;
         Last := 0;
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

   --  Both score rows and Hirschberg scratch space depend on line count.
   task Worker
     with
       Storage_Size =>
         2
         **20
         + 128
           * (Long_Long_Integer (A'Length) + Long_Long_Integer (B'Length))is
      entry Start;
   end Worker;
   task body Worker is
   begin
      accept Start do
         Run;
      end Start;
   end Worker;
begin
   Worker.Start;
end Line_Query;
