with Ada.Unchecked_Deallocation;
with SAT.Watches;
with SAT.Reasons; use SAT.Reasons;

package body SAT.Engine
  with SPARK_Mode
is
   function Count (Fixed : Assignment; K : Natural) return Natural
   with
     Ghost,
     Pre                => Fixed'First = 1 and then K <= Fixed'Last,
     Post               => Count'Result <= K,
     Subprogram_Variant => (Decreases => K);
   function Count (Fixed : Assignment; K : Natural) return Natural
   is (if K = 0
       then 0
       else Count (Fixed, K - 1) + Boolean'Pos (not Fixed (K)));

   function Remaining (Fixed : Assignment) return Natural
   is (Count (Fixed, Fixed'Last))
   with Ghost, Pre => Fixed'First = 1 and then Fixed'Last >= 0;

   procedure Decrease (Before, After : Assignment; V : Variable)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and then Before'Last in V .. Max_Variables
       and then After'First = 1
       and then After'Last = Before'Last
       and then not Before (V)
       and then After (V)
       and then (for all I in Before'Range =>
                   (if I /= V then Before (I) = After (I))),
     Post => Remaining (After) < Remaining (Before)
   is
   begin
      for I in Before'Range loop
         pragma
           Loop_Invariant
             (Count (Before, I)
                = Count (After, I) + (if I >= V then 1 else 0));
      end loop;
   end Decrease;

   type Action is (Done, Conflict, Force, Decide);

   procedure Run
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : out Verdict;
      Model    : out Assignment;
      Fixed    : in out Assignment)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, Literals, Ends)
       and then Fixed'First = 1
       and then Fixed'Last = Model'Last
       and then (for all B of Fixed => not B),
     Post => Correct (Literals, Ends, Result, Model)
   is
      N     : constant Natural := Model'Last;
      type Index_Access is access Watches.Table;
      procedure Free is new
        Ada.Unchecked_Deallocation (Watches.Table, Index_Access);
      Index : Index_Access := new Watches.Table (N, Ends'Last);

      W        : constant Assignment := Example (Literals, Ends, N)
      with Ghost;
      Possible : constant Boolean := Satisfies (Literals, Ends, W)
      with Ghost;

      function Context_OK return Boolean
      is (Fixed'First = 1
          and then Fixed'Last = N
          and then Model'First = 1
          and then Model'Last = N
          and then Valid (N, Literals, Ends)
          and then W'First = 1
          and then W'Last = N
          and then Possible = Satisfies (Literals, Ends, W))
      with Ghost;
      function Compatible return Boolean
      is (Possible
          and then (for all V in Fixed'Range =>
                      (if Fixed (V) then Model (V) = W (V))))
      with Ghost, Pre => Context_OK;

      type Step is record
         What   : Action;
         Choice : Literal;
      end record;

      function Blocked (L : Literal) return Boolean
      is (Fixed (abs L) and then not Holds (L, Model))
      with Ghost, Pre => Context_OK and then abs L in 1 .. N;

      --  A zero-sized explanation means no shortcut is available. In
      --  particular it never means the solver has derived a contradiction.
      function Sound (C : Clause) return Boolean
      is (C.Size = 0
          or else ((for all I in 1 .. C.Size => abs C.Data (I) in 1 .. N)
                   and then (if Possible
                             then
                               (for some I in 1 .. C.Size =>
                                  Holds (C.Data (I), W)))))
      with Ghost, Pre => Context_OK;

      function Explains (C : Clause; Except : Integer := 0) return Boolean
      is (Sound (C)
          and then (for all I in 1 .. C.Size =>
                      C.Data (I) = Except or else Blocked (C.Data (I))))
      with Ghost, Pre => Context_OK;

      Cache : array (1 .. 32) of Clause;
      Slot  : Positive range Cache'Range := 1;
      function Consistent return Boolean
      is (for all C of Cache => Sound (C))
      with Ghost, Pre => Context_OK;

      procedure Learn (C : Clause)
      with
        Pre  => Context_OK and then Consistent and then Sound (C),
        Post => Consistent
      is
      begin
         if C.Size > 0 then
            Cache (Slot) := C;
            Slot := (if Slot = Cache'Last then 1 else Slot + 1);
         end if;
      end Learn;

      --  Both antecedents are false except possibly at opposite
      --  polarities of the same (now unassigned) variable.
      procedure Combine (A, B : Clause; Pivot : Literal; R : out Clause)
      with
        Pre  =>
          Context_OK
          and then abs Pivot in 1 .. N
          and then not Fixed (abs Pivot)
          and then Explains (A, Pivot)
          and then Explains (B, -Pivot),
        Post => Explains (R)
      is
         OK : Boolean;
      begin
         if A.Size = 0 or else B.Size = 0 then
            R := (others => <>);
         else
            Resolve (A, B, abs Pivot, R, OK);
            if not OK then
               R.Size := 0;
            end if;
         end if;
      end Combine;

      --  One surviving occurrence forces its variable. Two occurrences
      --  suffice for a split, even when they name the same variable.
      function Examine (Row : Literal_Array) return Step
      with
        Pre  => Context_OK and then (for all L of Row => abs L in 1 .. N),
        Post =>
          (declare
             S : constant Step := Examine'Result;
           begin
             (case S.What is
                when Done           => (for some L of Row => Holds (L, Model)),
                when Conflict       => (for all L of Row => Blocked (L)),
                when Force | Decide =>
                  abs S.Choice in 1 .. N
                  and then not Fixed (abs S.Choice)
                  and then (if S.What = Force
                            then
                              (for all L of Row =>
                                 L = S.Choice or else Blocked (L)))))
      is
         First : Natural := 0;
      begin
         for I in Row'Range loop
            if not Fixed (abs Row (I)) then
               if First /= 0 then
                  return (Decide, Row (First));
               end if;
               First := I;
            elsif Holds (Row (I), Model) then
               return (Done, 1);
            end if;
            pragma
              Loop_Invariant
                (First = 0
                   or else (First in Row'First .. I
                            and then not Fixed (abs Row (First))));
            pragma
              Loop_Invariant
                (for all J in Row'First .. I =>
                   (if J /= First then Blocked (Row (J))));
         end loop;
         return (if First = 0 then (Conflict, 1) else (Force, Row (First)));
      end Examine;

      procedure Check_Clause (C : Positive; S : out Step; Reason : out Clause)
      with
        Pre  => Context_OK and then C in Ends'Range,
        Post =>
          (case S.What is
             when Done           =>
               (for some I in Start (Ends, C) .. Ends (C) =>
                  Holds (Literals (I), Model)),
             when Conflict       => not Compatible and then Explains (Reason),
             when Force | Decide =>
               abs S.Choice in 1 .. N
               and then not Fixed (abs S.Choice)
               and then (if S.What = Force
                         then
                           Explains (Reason, S.Choice)
                           and then (if Compatible then Holds (S.Choice, W))))
      is
         Row : Literal_Array renames Literals (Start (Ends, C) .. Ends (C));
      begin
         S := Examine (Row);
         Reason := (others => <>);
         if S.What in Force | Conflict and then Row'Length <= Limit then
            Reason.Size := Row'Length;
            Reason.Data (1 .. Reason.Size) := Row;
            pragma
              Assert
                (for all I in Row'Range =>
                   Reason.Data (I - Row'First + 1) = Literals (I));
            pragma
              Assert
                (if Possible
                   then (for some I in Row'Range => Holds (Literals (I), W)));
            pragma Assert (Sound (Reason));
         end if;
      end Check_Clause;

      procedure Inspect
        (Hint   : Natural;
         What   : out Action;
         Choice : out Literal;
         Reason : out Clause)
      with
        Pre  => Context_OK and then Consistent and then Hint <= Ends'Last,
        Post =>
          (case What is
             when Done           => Satisfies (Literals, Ends, Model),
             when Conflict       => not Compatible and then Explains (Reason),
             when Force | Decide =>
               abs Choice in 1 .. N
               and then not Fixed (abs Choice)
               and then (if What = Force
                         then
                           Explains (Reason, Choice)
                           and then (if Compatible then Holds (Choice, W))))
      is
         S : Step;
      begin
         if Hint /= 0 then
            Check_Clause (Hint, S, Reason);
            if S.What in Force | Conflict then
               What := S.What;
               Choice := S.Choice;
               return;
            end if;
         end if;
         for C of Cache loop
            if C.Size > 0 then
               S := Examine (C.Data (1 .. C.Size));
               if S.What in Force | Conflict then
                  What := S.What;
                  Choice := S.Choice;
                  Reason := C;
                  return;
               end if;
            end if;
         end loop;
         What := Done;
         Choice := 1;
         Reason := (others => <>);
         for C in Ends'Range loop
            Check_Clause (C, S, Reason);
            case S.What is
               when Done             =>
                  null;

               when Decide           =>
                  --  Prefer the first unresolved clause in input order.
                  --  Keep scanning for units before taking the decision.
                  if What = Done then
                     Choice := -S.Choice;
                     What := Decide;
                  end if;

               when Force | Conflict =>
                  What := S.What;
                  Choice := S.Choice;
                  return;
            end case;
            pragma Loop_Invariant (What in Done | Decide);
            pragma
              Loop_Invariant
                (if What = Decide
                   then abs Choice in 1 .. N and then not Fixed (abs Choice));
            pragma
              Loop_Invariant
                (if What = Done
                   then
                     (for all K in 1 .. C =>
                        (for some J in Start (Ends, K) .. Ends (K) =>
                           Holds (Literals (J), Model))));
         end loop;
      end Inspect;

      --  One assignment may expose several units. Return to its
      --  watch list after propagating the first implication. Keeping
      --  only a bounded set of outstanding lists is sufficient since
      --  Inspect falls back to a complete scan.
      Pending : Literal_Array (1 .. 64) := [others => 1];
      Top     : Natural range 0 .. Pending'Last := 0;
      procedure Propagate (Trigger : Literal; Hint : out Natural)
      with
        Pre  =>
          Context_OK
          and then abs Trigger in 1 .. N
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last,
        Post =>
          Hint <= Ends'Last
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last
      is
      begin
         if Top < Pending'Last then
            Top := Top + 1;
         end if;
         Pending (Top) := Trigger;
         Hint := 0;
         while Top > 0 loop
            pragma Loop_Variant (Decreases => Top);
            pragma
              Loop_Invariant
                (Index /= null
                   and then Index.Variables = N
                   and then Index.Clauses = Ends'Last);
            pragma Loop_Invariant (Hint = 0);
            if abs Pending (Top) in 1 .. N then
               Watches.Probe
                 (Index.all,
                  Literals,
                  Ends,
                  Fixed,
                  Model,
                  Pending (Top),
                  Hint);
               exit when Hint /= 0;
            end if;
            Top := Top - 1;
         end loop;
      end Propagate;

      --  A unit at level zero holds in every solution. Keep it through
      --  restarts, without saving a recursive frame or a conflict reason.
      procedure Propagate_Root
      with
        Pre  =>
          Context_OK
          and then Consistent
          and then (if Possible then Compatible)
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last,
        Post =>
          (if Possible then Compatible)
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last
      is
         Hint   : Natural := 0;
         What   : Action;
         Choice : Literal;
         Reason : Clause;
      begin
         loop
            pragma Loop_Invariant (if Possible then Compatible);
            pragma Loop_Invariant (Hint <= Ends'Last);
            pragma
              Loop_Invariant
                (Index /= null
                   and then Index.Variables = N
                   and then Index.Clauses = Ends'Last);
            pragma Loop_Variant (Decreases => Remaining (Fixed));
            Inspect (Hint, What, Choice, Reason);
            exit when What /= Force;
            pragma Assert (Explains (Reason, Choice));
            declare
               Prev : constant Assignment := Fixed
               with Ghost;
            begin
               Fixed (abs Choice) := True;
               Decrease (Prev, Fixed, abs Choice);
            end;
            Model (abs Choice) := Choice > 0;
            Propagate (-Choice, Hint);
         end loop;
      end Propagate_Root;

      type Outcome is (Found, Failed, Restart);
      --  Zero at entry means an unlimited final search. A bounded
      --  pass returns Restart as soon as it spends the last credit.
      Budget : Natural;
      procedure Explore
        (Trigger : Integer; Answer : out Outcome; Why : out Clause)
      with
        Pre                =>
          Context_OK
          and then Consistent
          and then Trigger in -N .. N
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last,
        Post               =>
          Fixed = Fixed'Old
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last
          and then Consistent
          and then (if Budget'Old = 0
                    then Budget = 0 and then Answer /= Restart)
          and then (if Answer = Restart then Budget = 0)
          and then (if Answer = Found
                    then Satisfies (Literals, Ends, Model)
                    else
                      Model = Model'Old
                      and then (if Answer = Failed
                                then not Compatible and then Explains (Why))),
        Subprogram_Variant => (Decreases => Remaining (Fixed));

      procedure Explore
        (Trigger : Integer; Answer : out Outcome; Why : out Clause)
      is
         What         : Action;
         Choice       : Literal;
         Hint         : Natural := 0;
         Reason, A, B : Clause;
      begin
         if Trigger /= 0 then
            Propagate (Trigger, Hint);
         end if;
         Inspect (Hint, What, Choice, Reason);
         Why := (others => <>);
         case What is
            when Done           =>
               Answer := Found;

            when Conflict       =>
               Answer := Failed;
               Why := Reason;

            when Force | Decide =>
               declare
                  V    : constant Variable := abs Choice;
                  Old  : constant Boolean := Model (V);
                  Prev : constant Assignment := Fixed
                  with Ghost;
               begin
                  Fixed (V) := True;
                  Decrease (Prev, Fixed, V);
                  Model (V) := Choice > 0;
                  Explore (-Choice, Answer, A);
                  Fixed (V) := False;
                  if Answer = Found then
                     return;
                  end if;
                  Model (V) := Old;
                  if Answer = Restart then
                     return;
                  end if;
                  pragma Assert (Explains (A, -Choice));
                  if A.Size > 0 and then not Mentions (A, V) then
                     --  This conflict is independent of the latest
                     --  assignment. Jump past it without a second branch.
                     Why := A;
                  elsif What = Force then
                     Combine (Reason, A, Choice, Why);
                  else
                     Learn (A);
                     if A.Size > 0 and then Budget > 0 then
                        Budget := Budget - 1;
                        if Budget = 0 then
                           Answer := Restart;
                           return;
                        end if;
                     end if;
                     Fixed (V) := True;
                     Decrease (Prev, Fixed, V);
                     Model (V) := Choice < 0;
                     Explore (Choice, Answer, B);
                     Fixed (V) := False;
                     if Answer = Found then
                        return;
                     end if;
                     Model (V) := Old;
                     if Answer = Restart then
                        return;
                     end if;
                     pragma Assert (Explains (B, Choice));
                     if B.Size > 0 and then not Mentions (B, V) then
                        Why := B;
                     else
                        Combine (B, A, Choice, Why);
                     end if;
                  end if;
               end;
         end case;
      end Explore;
      Final : Clause;
      State : Outcome;
   begin
      Model := [others => False];
      Watches.Build (Index.all, Literals, Ends);
      Propagate_Root;
      --  Retain learned clauses and watch positions across restarts.
      --  The final pass cannot request another restart.
      for Pass in 1 .. 3 loop
         Budget :=
           (case Pass is
              when 1      => 1024,
              when 2      => 4096,
              when others => 0);
         Explore (0, State, Final);
         exit when State /= Restart;
         pragma Assert (Budget = 0);
         pragma Loop_Invariant (Pass < 3 and then Consistent);
         pragma
           Loop_Invariant
             (Index /= null
                and then Index.Variables = N
                and then Index.Clauses = Ends'Last);
         pragma Loop_Invariant (if Possible then Compatible);
      end loop;
      pragma Assert (if State = Failed then Explains (Final));
      Result := (if State = Found then Satisfiable else Unsatisfiable);
      Free (Index);
   end Run;

   procedure Solve
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : out Verdict;
      Model    : out Assignment)
   is
      type Mask_Access is access Assignment;
      procedure Free is new
        Ada.Unchecked_Deallocation (Assignment, Mask_Access);
      Mask : Mask_Access := new Assignment'(1 .. Model'Last => False);
   begin
      Run (Literals, Ends, Result, Model, Mask.all);
      Free (Mask);
   end Solve;
end SAT.Engine;
