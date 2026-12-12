with SAT.Modulo;
with SAT.Engine;

package body SAT
  with SPARK_Mode
is
   type Plain is null record;
   function Fits (P : Plain; N : Natural) return Boolean
   is (N <= Max_Variables);
   function Admits (P : Plain; M : Assignment) return Boolean
   is (M'First = 1);
   package Boolean_Models is new SAT.Modulo (Plain, Fits, Admits);

   function Example
     (Literals : Literal_Array; Ends : End_Array; Variables : Natural)
      return Assignment
   is (Boolean_Models.Example ((null record), Literals, Ends, Variables));

   procedure Completeness
     (Literals : Literal_Array; Ends : End_Array; Candidate : Assignment) is
   begin
      Boolean_Models.Completeness ((null record), Literals, Ends, Candidate);
   end Completeness;

   procedure Solve
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : out Verdict;
      Model    : out Assignment) is
   begin
      Engine.Solve (Literals, Ends, Result, Model);
   end Solve;
end SAT;
