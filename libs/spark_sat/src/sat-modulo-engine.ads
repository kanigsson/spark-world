--  Probe is called on a complete Boolean candidate, and optionally
--  before each split. On rejection it marks a conflicting subset
--  of the theory atoms. Its proof obligation is Valid_Answer.

generic
   type Workspace (<>) is private;
   with function Atom_Count (P : Problem) return Natural;
   with
     function Ready (P : Problem; Work : Workspace) return Boolean
     with Ghost;
   with
     procedure Probe
       (P            : Problem;
        L            : Literal_Array;
        E            : End_Array;
        Fixed, Model : Assignment;
        Full         : Boolean;
        Work         : in out Workspace;
        OK           : out Boolean;
        Core         : out Assignment);
package SAT.Modulo.Engine with SPARK_Mode, Always_Terminates is
   procedure Solve
     (P           : Problem;
      Work        : in out Workspace;
      Literals    : Literal_Array;
      Ends        : End_Array;
      Result      : out Verdict;
      Model       : out Assignment;
      Incremental : Boolean := True)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, Literals, Ends)
       and then Fits (P, Model'Last)
       and then Atom_Count (P) <= Model'Last
       and then Ready (P, Work),
     Post =>
       Correct (P, Literals, Ends, Result, Model) and then Ready (P, Work);
end SAT.Modulo.Engine;
