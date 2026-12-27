with Solver_IO;
with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Integer_Text_IO;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;           use Ada.Text_IO;
with GNAT.OS_Lib;
with SAT;                   use SAT;
with SAT.DIMACS;
with SAT.Reference;

procedure Spark_Sat_Cli is
   Usage     : constant String :=
     "usage: spark-sat [--reference|--external] [FILE|-]";
   External  : constant Boolean :=
     Argument_Count > 0 and then Argument (1) = "--external";
   Reference : constant Boolean :=
     Argument_Count > 0 and then Argument (1) = "--reference";

   procedure Fail (Message : String) is
   begin
      Set_Exit_Status (Failure);
      Put_Line (Standard_Error, "spark-sat: " & Message);
   end Fail;

   procedure Report (Result : Verdict; Model : Assignment) is
   begin
      if Result = Unsatisfiable then
         Put_Line ("s UNSATISFIABLE");
         Flush;
         Set_Exit_Status (20);
         return;
      end if;

      Put_Line ("s SATISFIABLE");
      Put ("v");
      for I in Model'Range loop
         if I > 1 and then (I - 1) mod 128 = 0 then
            New_Line;
            Put ("v");
         end if;
         Put (' ');
         Ada.Integer_Text_IO.Put ((if Model (I) then I else -I), Width => 0);
      end loop;
      Put_Line (" 0");
      Flush;
      Set_Exit_Status (10);
   end Report;

   procedure Run (Text : String) is
      --  Even a one-digit token needs a separator before the next token.
      --  Size from actual input bytes, independently of the untrusted header.
      Bound           : constant Natural := Text'Length / 2 + 1;
      type Literal_Buffer is access Literal_Array;
      type End_Buffer is access End_Array;
      Literals        : constant Literal_Buffer :=
        new Literal_Array (1 .. Natural'Min (Bound, Max_Literals));
      Ends            : constant End_Buffer :=
        new End_Array (1 .. Natural'Min (Bound, Max_Clauses));
      Variables, L, C : Natural;
      Status          : DIMACS.Parse_Status;
   begin
      DIMACS.Parse (Text, Literals.all, Ends.all, Variables, L, C, Status);
      case Status is
         when DIMACS.Invalid_Input     =>
            Fail ("invalid DIMACS CNF");

         when DIMACS.Capacity_Exceeded =>
            Fail ("DIMACS CNF exceeds solver capacity");

         when DIMACS.Success           =>
            declare
               type Model_Buffer is access Assignment;
               Model    : constant Model_Buffer :=
                 new Assignment (1 .. Variables);
               Result   : Verdict;
               Accepted : Boolean;
            begin
               if External then
                  Solver_IO.Run
                    (Literals (1 .. L),
                     Ends (1 .. C),
                     Result,
                     Model.all,
                     Accepted);
                  if not Accepted then
                     Put_Line ("s UNKNOWN");
                     return;
                  end if;
               elsif Reference then
                  SAT.Reference.Solve
                    (Literals (1 .. L), Ends (1 .. C), Result, Model.all);
               else
                  Solve (Literals (1 .. L), Ends (1 .. C), Result, Model.all);
               end if;
               Report (Result, Model.all);
            end;
      end case;
   end Run;

   procedure Read_Input (Name : String) is
      package OS renames GNAT.OS_Lib;
      use type OS.File_Descriptor;
      FD     : constant OS.File_Descriptor :=
        (if Name = "-" then OS.Standin else OS.Open_Read (Name, OS.Binary));
      Buffer : String (1 .. 16_384);
      Count  : Integer;
      Data   : Unbounded_String;
   begin
      if FD = OS.Invalid_FD then
         Fail ("cannot open " & Name);
         return;
      end if;
      loop
         Count := OS.Read (FD, Buffer'Address, Buffer'Length);
         exit when Count <= 0 or else Length (Data) >= Positive'Last - Count;
         Append (Data, Buffer (1 .. Count));
      end loop;
      if Name /= "-" then
         OS.Close (FD);
      end if;
      if Count < 0 then
         Fail ("cannot read " & Name);
      elsif Count > 0 then
         Fail ("input too large");
      else
         Run (To_String (Data));
      end if;
   end Read_Input;

   File_Index : constant Positive := (if Reference or External then 2 else 1);
begin
   if Argument_Count = 1 and then Argument (1) = "--help" then
      Put_Line (Usage);
   elsif Argument_Count < File_Index then
      Read_Input ("-");
   elsif Argument_Count > File_Index
     or else (Argument (File_Index)'Length > 1
              and then Argument (File_Index) (1) = '-')
   then
      Fail (Usage);
   else
      Read_Input (Argument (File_Index));
   end if;
exception
   when Storage_Error =>
      Fail ("insufficient memory");
end Spark_Sat_Cli;
