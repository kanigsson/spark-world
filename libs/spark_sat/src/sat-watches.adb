package body SAT.Watches
  with SPARK_Mode
is
   use Occurrences;

   function Indexed
     (T : Table; Literals : Literal_Array; Ends : End_Array) return Boolean
   is (Ends'Last = T.Clauses and then Indexed (T.Map, Literals, Ends));

   function Valid_Queue (Q : Queue; Total, Clauses : Natural) return Boolean
   is (Q.Seed <= Clauses + 1
       and then Q.Tail <= Q.Capacity
       and then Q.Head <= Q.Tail + 1
       and then (for all I in Q.Head .. Q.Tail =>
                   Q.Events (I).First <= Q.Events (I).Last
                   and Q.Events (I).Last <= Total))
   with
     Ghost,
     Pre => Q.Capacity <= Max_Variables and then Clauses <= Max_Clauses;

   --  Seed represents the unvisited suffix of the initial sweep.
   --  Each assignment adds at most one span of affected clause IDs.
   --  Head and Tail grow until a closed state is restored.
   function Pending
     (Map : Occurrences.Table; Q : Queue; C : Positive) return Boolean
   is (C >= Q.Seed
       or else (for some I in Q.Head .. Q.Tail =>
                  (for some K in Q.Events (I).First .. Q.Events (I).Last =>
                     Clause_Id (Map, K) = C)))
   with
     Ghost,
     Pre =>
       Q.Tail <= Q.Capacity
       and then (for all I in Q.Head .. Q.Tail =>
                   Q.Events (I).Last <= Map.Total);

   --  A clause can leave the queue only when stable. Assign must
   --  requeue every clause that might lose that property.
   function Covered
     (Map          : Occurrences.Table;
      Q            : Queue;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment) return Boolean
   is (Valid_Queue (Q, Map.Total, Ends'Last)
       and then (for all C in Ends'Range =>
                   Pending (Map, Q, C)
                   or else Stable (Literals, Ends, Fixed, Model, C)))
   with
     Ghost,
     Pre =>
       Q.Capacity <= Max_Variables
       and then Fits (Literals, Ends, Fixed, Model);

   function Ready
     (T            : Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment) return Boolean
   is (T.Variables = Fixed'Last
       and then Covered (T.Map, T.Q, Literals, Ends, Fixed, Model));

   procedure Build (T : out Table; Literals : Literal_Array; Ends : End_Array)
   is
   begin
      Build (T.Map, Literals, Ends);
      T.Q.Seed := 1;
      T.Q.Head := 1;
      T.Q.Tail := 0;
      T.Q.Events := [others => (1, 0)];
      T.Watched := [others => (1, 1)];
   end Build;

   procedure Reset
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      Root         : Boolean) is
   begin
      T.Q.Seed := (if Root then 1 else Ends'Last + 1);
      T.Q.Head := 1;
      T.Q.Tail := 0;
   end Reset;

   procedure Assign
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : in out Assignment;
      Choice       : Literal)
   is
      X : constant Span := (First (T.Map, -Choice), Last (T.Map, -Choice));
   begin
      if X.First <= X.Last then
         T.Q.Tail := T.Q.Tail + 1;
         T.Q.Events (T.Q.Tail) := X;
      end if;
      pragma Assert (Covered (T.Map, T.Q, Literals, Ends, Fixed, Model));
      pragma
        Assert
          (for all C in Ends'Range =>
             (if (for some I in Start (Ends, C) .. Ends (C) =>
                    Literals (I) = -Choice)
              then Pending (T.Map, T.Q, C)));
      pragma
        Assert
          (for all C in Ends'Range =>
             (if not Pending (T.Map, T.Q, C)
              then
                Stable (Literals, Ends, Fixed, Model, C)
                and (for all I in Start (Ends, C) .. Ends (C) =>
                       Literals (I) /= -Choice)));
      Fixed (abs Choice) := True;
      Model (abs Choice) := Choice > 0;
      pragma
        Assert
          (for all J in Ends'Range =>
             Pending (T.Map, T.Q, J)
             or else Stable (Literals, Ends, Fixed, Model, J));
   end Assign;

   --  Two live watches certify stability even across backtracking.
   --  If one expired, look for a replacement before reporting a unit.
   procedure Check
     (Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      C            : Positive;
      W            : in out Pair;
      OK           : out Boolean)
   with
     Pre  => Fits (Literals, Ends, Fixed, Model) and then C in Ends'Range,
     Post => OK = Stable (Literals, Ends, Fixed, Model, C)
   is
      Lo : constant Positive := Start (Ends, C);
      Hi : constant Natural := Ends (C);
      A  : Natural := 0;
   begin
      --  A binary clause has no replacement watch. Check its two
      --  literals directly, without loading or writing a watch pair.
      if Hi = Lo + 1 then
         declare
            X : constant Literal := Literals (Lo);
            Y : constant Literal := Literals (Hi);
         begin
            OK :=
              (if Fixed (abs X)
               then
                 Holds (X, Model)
                 or else (Fixed (abs Y) and then Holds (Y, Model))
               else Live (Y, Fixed, Model));
            return;
         end;
      end if;
      if W.A in Lo .. Hi
        and then W.B in Lo .. Hi
        and then W.A /= W.B
        and then Live (Literals (W.A), Fixed, Model)
        and then Live (Literals (W.B), Fixed, Model)
      then
         OK := True;
         return;
      end if;
      for I in Lo .. Hi loop
         if Live (Literals (I), Fixed, Model) then
            if A /= 0 then
               W := (A, I);
               OK := True;
               return;
            elsif Fixed (abs Literals (I)) then
               OK := True;
               return;
            end if;
            A := I;
         end if;
         pragma
           Loop_Invariant
             (A = 0
                or else (A in Lo .. I
                         and then Live (Literals (A), Fixed, Model)));
         pragma
           Loop_Invariant
             (for all J in Lo .. I =>
                (if Live (Literals (J), Fixed, Model)
                 then J = A and then not Fixed (abs Literals (J))));
      end loop;
      OK := False;
   end Check;

   procedure Advance
     (Map          : Occurrences.Table;
      Q            : in out Queue;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      C            : Positive)
   with
     Pre  =>
       Fits (Literals, Ends, Fixed, Model)
       and then Indexed (Map, Literals, Ends)
       and then Q.Capacity = Fixed'Last
       and then Covered (Map, Q, Literals, Ends, Fixed, Model)
       and then C in Ends'Range
       and then Stable (Literals, Ends, Fixed, Model, C)
       and then (if Q.Seed <= Ends'Last
                 then C = Q.Seed
                 else
                   Q.Head <= Q.Tail
                   and then C = Clause_Id (Map, Q.Events (Q.Head).First)),
     Post =>
       Covered (Map, Q, Literals, Ends, Fixed, Model)
       and then Q.Tail = Q.Tail'Old
       and then (Q.Seed > Q.Seed'Old
                 or else (Q.Seed = Q.Seed'Old
                          and then (Q.Head > Q.Head'Old
                                    or else (Q.Head = Q.Head'Old
                                             and then Q.Head <= Q.Tail
                                             and then Q.Events (Q.Head).First
                                                      > Q.Events'Old (Q.Head)
                                                          .First))))
   is
   begin
      if Q.Seed <= Ends'Last then
         Q.Seed := Q.Seed + 1;
      elsif Q.Events (Q.Head).First = Q.Events (Q.Head).Last then
         Q.Head := Q.Head + 1;
      else
         Q.Events (Q.Head).First := Q.Events (Q.Head).First + 1;
      end if;
   end Advance;

   procedure Next
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      C            : out Natural)
   is
      OK            : Boolean;
      Original_Tail : constant Natural := T.Q.Tail
      with Ghost;
   begin
      while T.Q.Seed <= Ends'Last or else T.Q.Head <= T.Q.Tail loop
         pragma
           Loop_Invariant
             (Ready (T, Literals, Ends, Fixed, Model)
                and then T.Q.Tail = Original_Tail);
         pragma
           Loop_Variant
             (Increases => T.Q.Seed,
              Increases => T.Q.Head,
              Increases =>
                (if T.Q.Head <= T.Q.Tail
                 then T.Q.Events (T.Q.Head).First
                 else 0));
         C :=
           (if T.Q.Seed <= Ends'Last
            then T.Q.Seed
            else Clause_Id (T.Map, T.Q.Events (T.Q.Head).First));
         Check (Literals, Ends, Fixed, Model, C, T.Watched (C), OK);
         --  Leave the row pending. A forced assignment will satisfy
         --  it on the next visit. Conflicts unwind to a closed state.
         if not OK then
            return;
         end if;
         Advance (T.Map, T.Q, Literals, Ends, Fixed, Model, C);
      end loop;
      C := 0;
   end Next;
end SAT.Watches;
