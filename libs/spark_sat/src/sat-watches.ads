private package SAT.Watches
  with SPARK_Mode, Always_Terminates
is
   type Table (Variables, Clauses : Natural) is limited private
   with Default_Initial_Condition;
   procedure Build (T : out Table; Literals : Literal_Array; Ends : End_Array)
   with Pre => Valid (T.Variables, Literals, Ends) and Ends'Last = T.Clauses;

   --  A unit clause has one free occurrence with all others false.
   --  A conflicting clause has all its occurrences false.
   function Candidate
     (Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      C            : Positive) return Boolean
   is (for some J in Start (Ends, C) .. Ends (C) =>
         (not Fixed (abs Literals (J)) or else not Holds (Literals (J), Model))
         and (for all I in Start (Ends, C) .. Ends (C) =>
                (if I /= J
                 then
                   Fixed (abs Literals (I))
                   and not Holds (Literals (I), Model))))
   with
     Ghost,
     Pre =>
       Fixed'First = 1
       and then Fixed'Last >= 0
       and then Model'First = 1
       and then Model'Last = Fixed'Last
       and then Valid (Fixed'Last, Literals, Ends)
       and then C in Ends'Range;

   --  Trigger has just become false. A zero result makes no claim
   --  about other possible propagations.
   procedure Probe
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      Trigger      : Literal;
      C            : out Natural)
   with
     Pre  =>
       Valid (T.Variables, Literals, Ends)
       and then Ends'Last = T.Clauses
       and then Fixed'First = 1
       and then Fixed'Last = T.Variables
       and then Model'First = 1
       and then Model'Last = T.Variables
       and then abs Trigger in 1 .. T.Variables,
     Post =>
       C <= Ends'Last
       and then (if C /= 0 then Candidate (Literals, Ends, Fixed, Model, C));
private
   --  The sign of a link selects one of a clause's two watches.
   --  The sign of a literal selects one of two chains per bucket.
   subtype Link is Integer range -Max_Clauses .. Max_Clauses;
   type Watch is record
      Index : Natural;
      Next  : Link;
   end record;
   type Pair is array (Boolean) of Watch;
   type Chains is array (Boolean) of Link;
   type Watch_Array is array (Positive range <>) of Pair;
   type Head_Array is array (Positive range <>) of Chains;
   type Table (Variables, Clauses : Natural) is limited record
      Nodes : Watch_Array (1 .. Clauses) := [others => [others => (0, 0)]];
      Heads : Head_Array (1 .. Clauses) := [others => [others => 0]];
   end record;
end SAT.Watches;
