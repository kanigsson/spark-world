with SAT.Modulo;
with SAT.Modulo.Engine;

package body SAT
  with SPARK_Mode
is
   type Plain is null record;
   function Fits (P : Plain; N : Natural) return Boolean
   is (N <= Max_Variables);
   function Admits (P : Plain; M : Assignment) return Boolean
   is (M'First = 1);
   procedure Preserve (P : Plain; Source, Target : Assignment)
   with
     Ghost,
     Pre  =>
       Source'First = 1 and then Target'First = 1 and then Admits (P, Source),
     Post => Admits (P, Target);
   procedure Preserve (P : Plain; Source, Target : Assignment) is null;
   package Boolean_Models is new SAT.Modulo (Plain, Fits, Admits, Preserve);

   function Count (P : Plain) return Natural
   is (0);
   function Ready (P, Work : Plain) return Boolean
   is (True);
   procedure Probe
     (P            : Plain;
      L            : Literal_Array;
      E            : End_Array;
      Fixed, Model : Assignment;
      Full         : Boolean;
      Work         : in out Plain;
      OK           : out Boolean;
      Core         : out Assignment)
   with Post => OK
   is
      pragma Unreferenced (P, L, E, Fixed, Model, Full, Work);
   begin
      OK := True;
      Core := [others => False];
   end Probe;
   package Engine is new Boolean_Models.Engine (Plain, Count, Ready, Probe);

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
      Model    : out Assignment)
   is
      Work : Plain;
   begin
      Engine.Solve ((null record), Work, Literals, Ends, Result, Model, False);
   end Solve;
end SAT;
