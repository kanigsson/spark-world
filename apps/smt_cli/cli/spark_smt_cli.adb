with Ada.Command_Line; use Ada.Command_Line;
with Ada.Exceptions;
with Ada.Text_IO;      use Ada.Text_IO;
with Constraints;
with Expressions;      use Expressions;
with Sexprs;           use Sexprs;

procedure Spark_SMT_CLI is
   Usage                      : constant String :=
     "usage: spark-smt [--lazy|--external] [FILE|-]";
   External                   : constant Boolean :=
     Argument_Count > 0 and then Argument (1) = "--external";
   Lazy                       : constant Boolean :=
     Argument_Count > 0 and then Argument (1) = "--lazy";
   First                      : constant Positive :=
     (if Lazy or External then 2 else 1);
   Input                      : File_Type;
   Selected, Success_Messages : Boolean := False;
   Models                     : Boolean := True;

   function Count (N : Node) return Natural is
      S : constant String := Token (N);
   begin
      if (for some C of S => C not in '0' .. '9') then
         raise Input_Error with "expected a natural number";
      end if;
      return Natural'Value (S);
   end Count;

   function Option (N : Node) return Boolean is
      S : constant String := Token (N);
   begin
      if S not in "true" | "false" then
         raise Input_Error with "expected true or false";
      end if;
      return S = "true";
   end Option;

   function Execute (A : Nodes) return Boolean is
      N  : constant Natural := A'Length;
      Op : constant String := (if N = 0 then "" else Token (A (1)));
   begin
      if Op = "exit" and N = 1 then
         return False;
      elsif Op = "set-info" and N in 2 .. 3 then
         null;
      elsif Op = "set-option" and N = 3 then
         if Token (A (2)) = ":produce-models" then
            Models := Option (A (3));
         elsif Token (A (2)) = ":print-success" then
            Success_Messages := Option (A (3));
         else
            raise Input_Error with "unsupported option " & Token (A (2));
         end if;
      elsif Op = "set-logic" and N = 2 then
         if Selected then
            raise Input_Error with "logic already selected";
         end if;
         if Token (A (2)) = "QF_UF" then
            Initialize (Constraints.QF_UF);
         elsif Token (A (2)) = "QF_IDL" then
            Initialize (Constraints.QF_IDL);
         else
            raise Input_Error with "expected QF_UF or QF_IDL";
         end if;
         Selected := True;
      elsif not Selected then
         raise Input_Error with "select QF_UF or QF_IDL first";
      elsif Op = "declare-sort" and N = 3 then
         if Count (A (3)) /= 0 then
            raise Input_Error with "only nullary sorts supported";
         end if;
         Declare_Sort (A (2));
      elsif Op = "declare-const" and N = 3 then
         Declare_Symbol (A (2), [], A (3));
      elsif Op = "declare-fun" and N = 4 then
         Declare_Symbol (A (2), Items (A (3)), A (4));
      elsif Op = "assert" and N = 2 then
         Assert_Term (A (2));
      elsif Op = "push" and N = 2 then
         Push (Count (A (2)));
      elsif Op = "pop" and N = 2 then
         Pop (Count (A (2)));
      elsif Op = "check-sat" and N = 1 then
         Put_Line
           (case Constraints.Check (not Lazy, External) is
              when Constraints.Sat_Model => "sat",
              when Constraints.Refuted   => "unsat",
              when Constraints.Unknown   => "unknown");
         return True;
      elsif (Op = "get-model" and N = 1) or (Op = "get-value" and N = 2) then
         if not Models or else not Constraints.Querying then
            raise Input_Error with "no current model";
         end if;
         if Op = "get-model" then
            Get_Model;
         else
            Get_Values (Items (A (2)));
         end if;
         return True;
      else
         raise Input_Error with "unsupported command or wrong arity: " & Op;
      end if;
      if Success_Messages then
         Put_Line ("success");
      end if;
      return True;
   end Execute;

   procedure Fail (Message : String) is
   begin
      Set_Exit_Status (Failure);
      Put_Line
        (Standard_Error,
         "spark-smt: line" & Line_Number'Image & ": " & Message);
   end Fail;
begin
   if Argument_Count = 1 and then Argument (1) = "--help" then
      Put_Line (Usage);
      return;
   elsif Argument_Count > First then
      raise Input_Error with Usage;
   elsif Argument_Count = First and then Argument (First) /= "-" then
      Open (Input, In_File, Argument (First));
      Set_Input (Input);
   end if;
   loop
      declare
         Command : constant Natural := Read;
      begin
         exit when Command = 0 or else not Execute (Items (Command));
         Flush;
      end;
   end loop;
   if Is_Open (Input) then
      Close (Input);
   end if;
exception
   when E : Input_Error | Name_Error | Use_Error | Device_Error =>
      Fail (Ada.Exceptions.Exception_Message (E));
   when Constraint_Error =>
      Fail ("numeric or representation limit exceeded");
   when Storage_Error =>
      Fail ("insufficient memory or stack");
end Spark_SMT_CLI;
