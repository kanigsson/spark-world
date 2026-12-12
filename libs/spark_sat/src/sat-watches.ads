private with SAT.Occurrences;

private package SAT.Watches
  with SPARK_Mode, Always_Terminates
is
   type Table (Variables, Total, Clauses : Natural) is limited private
   with Default_Initial_Condition;

   --  A satisfied clause or two surviving occurrences require no action.
   function Live (L : Literal; Fixed, Model : Assignment) return Boolean
   is (not Fixed (abs L) or else Holds (L, Model))
   with Pre => abs L in Fixed'Range and abs L in Model'Range;

   function Fits
     (Literals : Literal_Array; Ends : End_Array; Fixed, Model : Assignment)
      return Boolean
   is (Fixed'First = 1
       and then Fixed'Last >= 0
       and then Model'First = 1
       and then Model'Last = Fixed'Last
       and then Valid (Fixed'Last, Literals, Ends))
   with Ghost;

   function Stable
     (Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      C            : Positive) return Boolean
   is (for some I in Start (Ends, C) .. Ends (C) =>
         Live (Literals (I), Fixed, Model)
         and then (Fixed (abs Literals (I))
                   or else (for some J in Start (Ends, C) .. Ends (C) =>
                              I /= J
                              and then Live (Literals (J), Fixed, Model))))
   with
     Ghost,
     Pre => Fits (Literals, Ends, Fixed, Model) and then C in Ends'Range;

   function Closed
     (Literals : Literal_Array; Ends : End_Array; Fixed, Model : Assignment)
      return Boolean
   is (for all C in Ends'Range => Stable (Literals, Ends, Fixed, Model, C))
   with Ghost, Pre => Fits (Literals, Ends, Fixed, Model);

   function Indexed
     (T : Table; Literals : Literal_Array; Ends : End_Array) return Boolean
   with Ghost;
   function Used (T : Table) return Natural
   with Ghost;
   function Ready
     (T            : Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment) return Boolean
   with Ghost, Pre => Fits (Literals, Ends, Fixed, Model);

   procedure Build (T : out Table; Literals : Literal_Array; Ends : End_Array)
   with
     Pre  =>
       Valid (T.Variables, Literals, Ends)
       and then T.Total = Literals'Last
       and then T.Clauses = Ends'Last,
     Post => Indexed (T, Literals, Ends);

   --  Start from the root, or from a closed state after backtracking.
   procedure Reset
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      Root         : Boolean)
   with
     Pre  =>
       Fits (Literals, Ends, Fixed, Model)
       and then Indexed (T, Literals, Ends)
       and then T.Variables = Fixed'Last
       and then (Root or else Closed (Literals, Ends, Fixed, Model)),
     Post =>
       Indexed (T, Literals, Ends)
       and then Ready (T, Literals, Ends, Fixed, Model)
       and then Used (T) = 0;

   procedure Assign
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : in out Assignment;
      Choice       : Literal)
   with
     Pre  =>
       Fits (Literals, Ends, Fixed, Model)
       and then Indexed (T, Literals, Ends)
       and then T.Variables = Fixed'Last
       and then Ready (T, Literals, Ends, Fixed, Model)
       and then Used (T) < T.Variables
       and then abs Choice in 1 .. Fixed'Last
       and then not Fixed (abs Choice),
     Post =>
       Used (T) <= Used (T)'Old + 1
       and then (for all V in Fixed'Range =>
                   Fixed (V) = (if V = abs Choice then True else Fixed'Old (V))
                   and Model (V)
                       = (if V = abs Choice
                          then Choice > 0
                          else Model'Old (V)))
       and then Indexed (T, Literals, Ends)
       and then Ready (T, Literals, Ends, Fixed, Model);

   --  A nonzero result names a unit or a conflict. Zero certifies
   --  propagation is complete for every original clause.
   procedure Next
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      C            : out Natural)
   with
     Pre  =>
       Fits (Literals, Ends, Fixed, Model)
       and then Indexed (T, Literals, Ends)
       and then T.Variables = Fixed'Last
       and then Ready (T, Literals, Ends, Fixed, Model),
     Post =>
       Used (T) = Used (T)'Old
       and then Indexed (T, Literals, Ends)
       and then Ready (T, Literals, Ends, Fixed, Model)
       and then C <= Ends'Last
       and then (if C = 0
                 then Closed (Literals, Ends, Fixed, Model)
                 else not Stable (Literals, Ends, Fixed, Model, C));
private
   type Span is record
      First : Positive := 1;
      Last  : Natural := 0;
   end record;
   type Spans is array (Positive range <>) of Span;
   type Queue (Capacity : Natural) is record
      Seed, Head : Positive := 1;
      Tail       : Natural := 0;
      Events     : Spans (1 .. Capacity);
   end record;
   type Pair is record
      A, B : Positive := 1;
   end record;
   type Pairs is array (Positive range <>) of Pair;
   type Table (Variables, Total, Clauses : Natural) is limited record
      Map     : Occurrences.Table (Variables, Total);
      Q       : Queue (Variables);
      Watched : Pairs (1 .. Clauses);
   end record;
   function Used (T : Table) return Natural
   is (T.Q.Tail);
end SAT.Watches;
