with Ada.Command_Line; use Ada.Command_Line;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with AdaSAT.Builders;
with AdaSAT.Formulas;
with AdaSAT.Helpers;
with Bench_Timing;     use Bench_Timing;
with SAT.DIMACS;

--  The Python caller checks assignments against the original clauses.

procedure Compare_SAT is
   package IO renames Ada.Streams.Stream_IO;

   function Load (Path : String) return String is
      F : IO.File_Type;
   begin
      IO.Open (F, IO.In_File, Path);
      return Text : String (1 .. Natural (IO.Size (F))) do
         String'Read (IO.Stream (F), Text);
         IO.Close (F);
      end return;
   end Load;

   procedure Print_Peak is
      F : File_Type;
   begin
      Open (F, In_File, "/proc/self/status");
      while not End_Of_File (F) loop
         declare
            Line : constant String := Get_Line (F);
         begin
            if Line'Length >= 6 and then Line (1 .. 6) = "VmHWM:" then
               Put_Line (Line);
               exit;
            end if;
         end;
      end loop;
      Close (F);
   end Print_Peak;

   Solver : constant String := Argument (1);
   Batch  : constant Boolean := Argument (2) = "--batch";

   procedure Measure (Text : String) is
      --  Leave stack space for the solvers on large trace snapshots.
      type Literal_Buffer is access SAT.Literal_Array;
      type End_Buffer is access SAT.End_Array;
      procedure Free is new
        Ada.Unchecked_Deallocation (SAT.Literal_Array, Literal_Buffer);
      procedure Free is new
        Ada.Unchecked_Deallocation (SAT.End_Array, End_Buffer);
      Literals                               : Literal_Buffer :=
        new SAT.Literal_Array (1 .. Text'Length / 2 + 1);
      Ends                                   : End_Buffer :=
        new SAT.End_Array (1 .. Text'Length / 2 + 1);
      Variables, Literal_Count, Clause_Count : Natural;
      Status                                 : SAT.DIMACS.Parse_Status;

      function Convert return AdaSAT.Formulas.Formula is
         use type AdaSAT.Variable;
         F     : AdaSAT.Builders.Formula_Builder;
         C     : AdaSAT.Builders.Clause_Builder;
         First : Positive := 1;
      begin
         for Last of Ends (1 .. Clause_Count) loop
            for L of Literals (First .. Last) loop
               C.Add
                 (if L < 0
                  then -AdaSAT.Variable (-L)
                  else +AdaSAT.Variable (L));
            end loop;
            F.Add (C.Build);
            First := Last + 1;
         end loop;
         return F.Build;
      end Convert;

      use type SAT.DIMACS.Parse_Status;
      use type SAT.Verdict;
      use type AdaSAT.Variable_Value;
      Start                   : Stopwatch := Started;
      Parsing, Setup, Solving : Duration;
   begin
      SAT.DIMACS.Parse
        (Text,
         Literals.all,
         Ends.all,
         Variables,
         Literal_Count,
         Clause_Count,
         Status);
      Parsing := Elapsed (Start);
      if Status /= SAT.DIMACS.Success then
         raise Program_Error with Status'Image;
      end if;
      Start := Started;
      declare
         Result : SAT.Verdict;
         Model  : SAT.Assignment (1 .. Variables);
      begin
         if Solver = "adasat" then
            declare
               F     : constant AdaSAT.Formulas.Formula := Convert;
               M     : AdaSAT.Model (1 .. AdaSAT.Variable (Variables)) :=
                 [others => AdaSAT.Unset];
               Found : Boolean;
            begin
               Setup := Elapsed (Start);
               Start := Started;
               Found := AdaSAT.Helpers.DPLL_Solve (F, M);
               Solving := Elapsed (Start);
               Result :=
                 (if Found then SAT.Satisfiable else SAT.Unsatisfiable);
               if Found then
                  for I in M'Range loop
                     if M (I) = AdaSAT.Unset then
                        raise Program_Error with "incomplete AdaSAT model";
                     end if;
                     Model (Integer (I)) := M (I) = AdaSAT.True;
                  end loop;
               end if;
            end;
         elsif Solver = "spark" then
            Setup := Elapsed (Start);
            Start := Started;
            SAT.Solve
              (Literals (1 .. Literal_Count),
               Ends (1 .. Clause_Count),
               Result,
               Model);
            Solving := Elapsed (Start);
         else
            raise Program_Error with "unknown solver";
         end if;
         Put_Line (Parsing'Image & Setup'Image & Solving'Image);
         if not Batch then
            Print_Peak;
         end if;
         if Result = SAT.Satisfiable then
            for Value of Model loop
               Put (if Value then '1' else '0');
            end loop;
            New_Line;
         else
            Put_Line ("UNSAT");
         end if;
      end;
      Free (Literals);
      Free (Ends);
   end Measure;

begin
   if Batch then
      --  Each snapshot has a DIMACS header and one line of clause data.
      while not End_Of_File loop
         declare
            Header  : constant String := Get_Line;
            Clauses : constant String := Get_Line;
         begin
            Measure (Header & ASCII.LF & Clauses);
         end;
      end loop;
   else
      Measure (Load (Argument (2)));
   end if;
end Compare_SAT;
