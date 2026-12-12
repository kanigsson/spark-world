with SAT;

package SMT.IDL.Theory
  with SPARK_Mode, Always_Terminates
is
   type Result (Nodes, Atom_Count : Natural) is record
      Consistent : Boolean;
      Values     : Value_Array (1 .. Nodes);
      Edges      : Path (1 .. Nodes);
      Used       : Natural;
      Conflict   : SAT.Assignment (1 .. Atom_Count);
   end record;

   function Correct
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; R : Result)
      return Boolean
   is (R.Atom_Count = Atoms'Last
       and then R.Used <= R.Nodes
       and then (for all I in Atoms'Range =>
                   (if R.Conflict (I) then Fixed (I) and not R.Consistent))
       and then (if R.Consistent
                 then
                   R.Used = 0
                   and then (for all D of R.Values => D in -2**52 .. 0)
                   and then Realizes (Atoms, Fixed, Model, R.Values)
                 else
                   Negative_Cycle
                     (Atoms, R.Conflict, Model, R.Edges (1 .. R.Used))))
   with
     Ghost,
     Pre =>
       Valid (R.Nodes, Atoms)
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model);

   --  Any previous potential can be reused, even after backtracking.
   --  Reset very low labels to leave space for another Nodes passes.
   function Extend
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; Seed : Value_Array)
      return Result
   with
     Pre  =>
       Seed'First = 1
       and then Seed'Last >= 0
       and then Valid (Seed'Last, Atoms)
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model),
     Post =>
       Extend'Result.Nodes = Seed'Last
       and then Correct (Atoms, Fixed, Model, Extend'Result);

   function Check
     (Nodes : Natural; Atoms : Atom_Array; Fixed, Model : SAT.Assignment)
      return Result
   is (Extend (Atoms, Fixed, Model, [1 .. Nodes => 0]))
   with
     Pre  =>
       Valid (Nodes, Atoms)
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model),
     Post =>
       Check'Result.Nodes = Nodes
       and then Correct (Atoms, Fixed, Model, Check'Result);
end SMT.IDL.Theory;
