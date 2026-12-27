with Ada.Unchecked_Deallocation;
with SAT.Watches;
with SAT.Reasons; use SAT.Reasons;

package body SAT.Modulo.Engine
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

   procedure Has_Free (Fixed : Assignment; V : Variable)
   with
     Ghost,
     Pre  => Fixed'First = 1 and then V <= Fixed'Last and then not Fixed (V),
     Post => Remaining (Fixed) > 0
   is
   begin
      for I in V .. Fixed'Last loop
         pragma Loop_Invariant (Count (Fixed, I) > 0);
      end loop;
   end Has_Free;

   type Action is (Done, Conflict, Force, Decide);

   procedure Run
     (P           : Problem;
      Work        : in out Workspace;
      Incremental : Boolean;
      Literals    : Literal_Array;
      Ends        : End_Array;
      Result      : out Verdict;
      Model       : out Assignment;
      Fixed       : in out Assignment)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, Literals, Ends)
       and then Fits (P, Model'Last)
       and then Atom_Count (P) <= Model'Last
       and then Ready (P, Work)
       and then Fixed'First = 1
       and then Fixed'Last = Model'Last
       and then (for all B of Fixed => not B),
     Post =>
       Correct (P, Literals, Ends, Result, Model) and then Ready (P, Work)
   is
      N     : constant Natural := Model'Last;
      type Index_Access is access Watches.Table;
      procedure Free is new
        Ada.Unchecked_Deallocation (Watches.Table, Index_Access);
      Index : Index_Access := new Watches.Table (N, Literals'Last, Ends'Last);

      W        : constant Assignment := Example (P, Literals, Ends, N)
      with Ghost;
      Possible : constant Boolean := Solution (P, Literals, Ends, W)
      with Ghost;

      function Context_OK return Boolean
      is (Fixed'First = 1
          and then Fixed'Last = N
          and then Model'First = 1
          and then Model'Last = N
          and then Valid (N, Literals, Ends)
          and then Fits (P, N)
          and then Atom_Count (P) <= N
          and then W'First = 1
          and then W'Last = N
          and then Possible = Solution (P, Literals, Ends, W))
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

      function Available return Boolean
      is (Index /= null
          and then Index.Variables = N
          and then Watches.Indexed (Index.all, Literals, Ends))
      with Ghost;
      function Prepared return Boolean
      is (Available
          and then Watches.Ready (Index.all, Literals, Ends, Fixed, Model)
          and then Watches.Used (Index.all) <= N - Remaining (Fixed))
      with Ghost, Pre => Context_OK;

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
                when Done           =>
                  (for some L of Row => Fixed (abs L) and Holds (L, Model)),
                when Conflict       => (for all L of Row => Blocked (L)),
                when Force | Decide =>
                  abs S.Choice in 1 .. N
                  and then not Fixed (abs S.Choice)
                  and then (if S.What = Decide
                            then
                              (for some I in Row'Range =>
                                 not Fixed (abs Row (I))
                                 and then (for some J in Row'Range =>
                                             J /= I
                                             and then not Fixed
                                                            (abs Row (J)))))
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
          (if S.What in Done | Decide
           then Watches.Stable (Literals, Ends, Fixed, Model, C))
          and then (case S.What is
                      when Done           =>
                        (for some I in Start (Ends, C) .. Ends (C) =>
                           Holds (Literals (I), Model)),
                      when Conflict       =>
                        not Compatible and then Explains (Reason),
                      when Force | Decide =>
                        abs S.Choice in 1 .. N
                        and then not Fixed (abs S.Choice)
                        and then (if S.What = Force
                                  then
                                    Explains (Reason, S.Choice)
                                    and then (if Compatible
                                              then Holds (S.Choice, W))))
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
        Pre  =>
          Context_OK
          and then Consistent
          and then Hint <= Ends'Last
          and then (if Hint = 0
                    then Watches.Closed (Literals, Ends, Fixed, Model)
                    else
                      not Watches.Stable (Literals, Ends, Fixed, Model, Hint)),
        Post =>
          (if What in Done | Decide
           then Watches.Closed (Literals, Ends, Fixed, Model))
          and then (case What is
                      when Done           => Satisfies (Literals, Ends, Model),
                      when Conflict       =>
                        not Compatible and then Explains (Reason),
                      when Force | Decide =>
                        abs Choice in 1 .. N
                        and then not Fixed (abs Choice)
                        and then (if What = Force
                                  then
                                    Explains (Reason, Choice)
                                    and then (if Compatible
                                              then Holds (Choice, W))))
      is
         S : Step;
      begin
         if Hint /= 0 then
            Check_Clause (Hint, S, Reason);
            What := S.What;
            Choice := S.Choice;
            return;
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
                  --  The queue certified closure before this scan.
                  Choice := -S.Choice;
                  What := Decide;
                  return;

               when Force | Conflict =>
                  What := S.What;
                  Choice := S.Choice;
                  return;
            end case;
            pragma Loop_Invariant (What = Done);
            pragma
              Loop_Invariant
                (for all K in 1 .. C =>
                   (for some J in Start (Ends, K) .. Ends (K) =>
                      Holds (Literals (J), Model)));
         end loop;
      end Inspect;

      procedure Push (Choice : Literal)
      with
        Pre  =>
          Context_OK
          and then Prepared
          and then abs Choice in 1 .. N
          and then not Fixed (abs Choice),
        Post =>
          Prepared
          and then Remaining (Fixed) < Remaining (Fixed'Old)
          and then (for all V in Fixed'Range =>
                      Fixed (V)
                      = (if V = abs Choice then True else Fixed'Old (V))
                      and Model (V)
                          = (if V = abs Choice
                             then Choice > 0
                             else Model'Old (V)))
      is
         Prev : constant Assignment := Fixed
         with Ghost;
      begin
         Has_Free (Fixed, abs Choice);
         Watches.Assign (Index.all, Literals, Ends, Fixed, Model, Choice);
         Decrease (Prev, Fixed, abs Choice);
      end Push;

      --  A unit at level zero holds in every solution. Keep it through
      --  restarts, without saving a recursive frame or a conflict reason.
      procedure Propagate_Root (Conflict_Found : out Boolean)
      with
        Pre  =>
          Context_OK
          and then Consistent
          and then Prepared
          and then (if Possible then Compatible),
        Post =>
          Available
          and then (if Possible then Compatible and then not Conflict_Found)
          and then (if not Conflict_Found
                    then Watches.Closed (Literals, Ends, Fixed, Model))
      is
         Hint   : Natural;
         S      : Step;
         Reason : Clause;
      begin
         loop
            pragma Loop_Invariant (if Possible then Compatible);
            pragma Loop_Invariant (Prepared);
            pragma Loop_Variant (Decreases => Remaining (Fixed));
            Watches.Next (Index.all, Literals, Ends, Fixed, Model, Hint);
            if Hint = 0 then
               Conflict_Found := False;
               return;
            end if;
            Check_Clause (Hint, S, Reason);
            if S.What = Conflict then
               Conflict_Found := True;
               return;
            end if;
            pragma
              Assert (S.What = Force and then Explains (Reason, S.Choice));
            Push (S.Choice);
         end loop;
      end Propagate_Root;

      --  Re-establish the propagation invariant after undoing a branch.
      procedure Restore (Before, Values : Assignment)
      with
        Ghost,
        Pre  =>
          Context_OK
          and then Before'First = 1
          and then Before'Last = N
          and then Values'First = 1
          and then Values'Last = N
          and then Before = Fixed
          and then Values = Model
          and then Watches.Closed (Literals, Ends, Before, Values),
        Post => Watches.Closed (Literals, Ends, Fixed, Model)
      is
      begin
         for C in Ends'Range loop
            pragma Assert (Watches.Stable (Literals, Ends, Before, Values, C));
            pragma
              Loop_Invariant
                (for all I in 1 .. C =>
                   Watches.Stable (Literals, Ends, Fixed, Model, I));
         end loop;
      end Restore;

      procedure Consult
        (What : in out Action; Choice : in out Literal; Reason : out Clause)
      with
        Pre  =>
          Context_OK
          and then Ready (P, Work)
          and then What in Done | Decide
          and then (if What = Done
                    then Satisfies (Literals, Ends, Model)
                    else
                      abs Choice in Fixed'Range
                      and then not Fixed (abs Choice)),
        Post =>
          Ready (P, Work)
          and then (case What is
                      when Done     => Solution (P, Literals, Ends, Model),
                      when Conflict =>
                        not Compatible and then Explains (Reason),
                      when Decide   =>
                        abs Choice in Fixed'Range
                        and then not Fixed (abs Choice),
                      when Force    => False)
      is
         Core : Assignment (1 .. Atom_Count (P));
         OK   : Boolean;
      begin
         Probe (P, Literals, Ends, Fixed, Model, What = Done, Work, OK, Core);
         pragma
           Assert
             (Valid_Answer (P, Literals, Ends, Model, What = Done, OK, Core));
         Reason := (others => <>);
         if OK then
            return;
         end if;
         --  A rejected total candidate can depend on a value which
         --  Boolean search left free. Split on it before backtracking.
         for V in Core'Range loop
            if Core (V) and then not Fixed (V) then
               What := Decide;
               Choice := (if Model (V) then -V else V);
               return;
            end if;
            pragma
              Loop_Invariant
                (for all I in 1 .. V => (if Core (I) then Fixed (I)));
         end loop;
         What := Conflict;
         pragma Assert (not Compatible);
         for V in Core'Range loop
            if Core (V) then
               if Reason.Size = Limit then
                  Reason.Size := 0;
                  return;
               end if;
               Reason.Size := Reason.Size + 1;
               Reason.Data (Reason.Size) := (if Model (V) then -V else V);
            end if;
            pragma
              Loop_Invariant
                (for all I in 1 .. Reason.Size =>
                   abs Reason.Data (I) in Fixed'Range
                   and then Blocked (Reason.Data (I)));
            pragma
              Loop_Invariant
                (for all I in 1 .. V =>
                   (if Core (I)
                    then Contains (Reason, (if Model (I) then -I else I))));
         end loop;
      end Consult;

      type Outcome is (Found, Failed, Restart);
      --  Zero at entry means an unlimited final search. A bounded
      --  pass returns Restart as soon as it spends the last credit.
      Budget : Natural;
      procedure Explore (Answer : out Outcome; Why : out Clause)
      with
        Pre                =>
          Context_OK
          and then Consistent
          and then Prepared
          and then Ready (P, Work),
        Post               =>
          Fixed = Fixed'Old
          and then Ready (P, Work)
          and then Available
          and then Consistent
          and then (if Budget'Old = 0
                    then Budget = 0 and then Answer /= Restart)
          and then (if Answer = Restart then Budget = 0)
          and then (if Answer = Found
                    then Solution (P, Literals, Ends, Model)
                    else
                      Model = Model'Old
                      and then (if Answer = Failed
                                then not Compatible and then Explains (Why))),
        Subprogram_Variant => (Decreases => Remaining (Fixed));

      procedure Explore (Answer : out Outcome; Why : out Clause) is
         What      : Action;
         Choice    : Literal;
         Hint      : Natural;
         Reason, A : Clause;
      begin
         Watches.Next (Index.all, Literals, Ends, Fixed, Model, Hint);
         Inspect (Hint, What, Choice, Reason);
         if What = Done or else (What = Decide and then Incremental) then
            Consult (What, Choice, Reason);
         end if;
         Why := (others => <>);
         case What is
            when Done           =>
               Answer := Found;

            when Conflict       =>
               Answer := Failed;
               Why := Reason;

            when Force | Decide =>
               declare
                  V      : constant Variable := abs Choice;
                  Old    : constant Boolean := Model (V);
                  Values : constant Assignment := Model
                  with Ghost;
                  Prev   : constant Assignment := Fixed
                  with Ghost;
               begin
                  Push (Choice);
                  Explore (Answer, A);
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
                     Restore (Prev, Values);
                     Watches.Reset
                       (Index.all, Literals, Ends, Fixed, Model, False);
                     Push (-Choice);
                     Decrease (Prev, Fixed, V);
                     --  A decision has no antecedent. Reuse its storage.
                     Explore (Answer, Reason);
                     Fixed (V) := False;
                     if Answer = Found then
                        return;
                     end if;
                     Model (V) := Old;
                     if Answer = Restart then
                        return;
                     end if;
                     pragma Assert (Explains (Reason, Choice));
                     if Reason.Size > 0 and then not Mentions (Reason, V) then
                        Why := Reason;
                     else
                        Combine (Reason, A, Choice, Why);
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
      Watches.Reset (Index.all, Literals, Ends, Fixed, Model, True);
      declare
         Conflict_Found : Boolean;
      begin
         Propagate_Root (Conflict_Found);
         if Conflict_Found then
            Result := Unsatisfiable;
            Free (Index);
            return;
         end if;
      end;
      --  Retain learned clauses and watch positions across restarts.
      --  The final pass cannot request another restart.
      for Pass in 1 .. 3 loop
         pragma Loop_Invariant (Consistent and then Ready (P, Work));
         pragma Loop_Invariant (Available);
         pragma Loop_Invariant (Watches.Closed (Literals, Ends, Fixed, Model));
         pragma Loop_Invariant (if Possible then Compatible);
         Budget :=
           (case Pass is
              when 1      => 1024,
              when 2      => 4096,
              when others => 0);
         Watches.Reset (Index.all, Literals, Ends, Fixed, Model, False);
         declare
            Before : constant Assignment := Fixed
            with Ghost;
            Values : constant Assignment := Model
            with Ghost;
         begin
            Explore (State, Final);
            exit when State /= Restart;
            Restore (Before, Values);
         end;
         pragma Assert (Budget = 0 and then Pass < 3);
      end loop;
      pragma Assert (if State = Failed then Explains (Final));
      Result := (if State = Found then Satisfiable else Unsatisfiable);
      Free (Index);
   end Run;

   procedure Check_Refutation
     (P        : Problem;
      Initial  : Workspace;
      L        : Literal_Array;
      E        : End_Array;
      N        : Natural;
      Extended : Literal_Array;
      Bounds   : End_Array;
      Proof    : SAT.Proofs.Certificate;
      Accepted : out Boolean)
   is
      Work     : Workspace := Initial;
      --  Any solution for the original problem must also satisfy every
      --  extra clause, contradicting the propositional refutation.
      W        : constant Assignment (1 .. N) := Example (P, L, E, N)
      with Ghost;
      Possible : constant Boolean := Has_Model (P, L, E, N)
      with Ghost;
      Fixed    : Assignment (1 .. N);
      Model    : Assignment (1 .. N) := [others => False];
      Core     : Assignment (1 .. Atom_Count (P));
      OK       : Boolean;
      procedure Exclude
      with
        Ghost,
        Pre  =>
          Valid (N, Extended, Bounds)
          and then W'First = 1
          and then W'Last = N
          and then (if Possible then Satisfies (Extended, Bounds, W))
          and then not SAT.Has_Model (Extended, Bounds, N),
        Post => not Possible
      is
      begin
         if Possible then
            SAT.Completeness (Extended, Bounds, W);
         end if;
      end Exclude;
   begin
      Accepted := False;
      if not Valid (N, Extended, Bounds)
        or else Extended'Last < L'Last
        or else Bounds'Last < E'Last
        or else Extended (1 .. L'Last) /= L
        or else Bounds (1 .. E'Last) /= E
      then
         return;
      end if;
      for C in 1 .. Bounds'Last loop
         pragma Loop_Invariant (Ready (P, Work));
         pragma
           Loop_Invariant
             (if Possible
                then
                  (for all I in 1 .. C - 1 =>
                     (for some J in Start (Bounds, I) .. Bounds (I) =>
                        Holds (Extended (J), W))));
         if C <= E'Last then
            pragma Assert (Start (Bounds, C) = Start (E, C));
            pragma Assert (Bounds (C) = E (C));
            pragma
              Assert
                (if Possible
                   then
                     (for some J in Start (E, C) .. E (C) =>
                        Holds (L (J), W)));
            pragma
              Assert
                (for all J in Start (E, C) .. E (C) =>
                   Holds (L (J), W) = Holds (Extended (J), W));
            pragma
              Assert
                (if Possible
                   then
                     (for some J in Start (Bounds, C) .. Bounds (C) =>
                        Holds (Extended (J), W)));
         else
            --  Falsify this lemma alone. The probe may use cached data,
            --  but every member of its conflict must occur in this row.
            Fixed := [others => False];
            for J in Start (Bounds, C) .. Bounds (C) loop
               declare
                  X : constant Literal := Extended (J);
               begin
                  if abs X > Core'Last then
                     return;
                  end if;
                  Fixed (abs X) := True;
                  Model (abs X) := X < 0;
               end;
               pragma
                 Loop_Invariant
                   (for all I in Core'Range =>
                      (if Fixed (I) and then Model (I) /= W (I)
                       then
                         (for some K in Start (Bounds, C) .. J =>
                            Holds (Extended (K), W))));
            end loop;
            Probe (P, L, E, Fixed, Model, False, Work, OK, Core);
            if OK
              or else (for some I in Core'Range =>
                         Core (I) and then not Fixed (I))
            then
               return;
            end if;
            pragma
              Assert
                (if Possible
                   then
                     (for some I in Core'Range =>
                        Fixed (I) and then Model (I) /= W (I)));
         end if;
      end loop;
      if SAT.Proofs.Refuted (Extended, Bounds, N, Proof) then
         Exclude;
         Accepted := True;
      end if;
   end Check_Refutation;

   procedure Solve
     (P           : Problem;
      Work        : in out Workspace;
      Literals    : Literal_Array;
      Ends        : End_Array;
      Result      : out Verdict;
      Model       : out Assignment;
      Incremental : Boolean := True)
   is
      type Mask_Access is access Assignment;
      procedure Free is new
        Ada.Unchecked_Deallocation (Assignment, Mask_Access);
      Mask : Mask_Access := new Assignment'(1 .. Model'Last => False);
   begin
      Run (P, Work, Incremental, Literals, Ends, Result, Model, Mask.all);
      Free (Mask);
   end Solve;
end SAT.Modulo.Engine;
