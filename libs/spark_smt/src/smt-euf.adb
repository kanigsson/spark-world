package body SMT.EUF
  with SPARK_Mode
is
   function Input
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment) return Boolean
   is (Valid (T, A, E)
       and then Fixed'First = 1
       and then Fixed'Last >= E'Last
       and then Model'First = 1
       and then Model'Last >= E'Last)
   with Ghost;

   function Sized (P : Partition; N : Natural) return Boolean
   is (P'First = 1 and then P'Last = N)
   with Ghost;

   function Equalities
     (E : Atom_Array; Fixed, Model : SAT.Assignment; P : Partition)
      return Boolean
   is (for all I in E'Range =>
         (if Fixed (I) and Model (I) then P (E (I).Left) = P (E (I).Right)))
   with
     Ghost,
     Pre =>
       E'First = 1
       and E'Last >= 0
       and Fixed'First = 1
       and Fixed'Last >= E'Last
       and Model'First = 1
       and Model'Last >= E'Last
       and (for all B of E => B.Left in P'Range and B.Right in P'Range);

   --  A nonzero source is the asserting atom, otherwise the pair is
   --  justified by congruence. Left = 0 means the partition is closed.
   type Pair is record
      Left, Right, Source : Natural;
   end record;

   function Choose
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      P            : Partition) return Pair
   with
     Pre  => Input (T, A, E, Fixed, Model) and then Sized (P, T'Last),
     Post =>
       (declare
          R : constant Pair := Choose'Result;
        begin
          (if R.Left = 0
           then Congruent (T, A, P) and then Equalities (E, Fixed, Model, P)
           else
             R.Left in P'Range
             and then R.Right in P'Range
             and then P (R.Left) /= P (R.Right)
             and then (if R.Source = 0
                       then
                         R.Left < R.Right
                         and then Same_Application (T, A, P, R.Left, R.Right)
                       else
                         R.Source in E'Range
                         and then Fixed (R.Source)
                         and then Model (R.Source)
                         and then E (R.Source).Left = R.Left
                         and then E (R.Source).Right = R.Right)))
   is
   begin
      for I in E'Range loop
         if Fixed (I)
           and then Model (I)
           and then P (E (I).Left) /= P (E (I).Right)
         then
            return (E (I).Left, E (I).Right, I);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if Fixed (J) and Model (J)
                 then P (E (J).Left) = P (E (J).Right)));
      end loop;
      for J in T'Range loop
         for I in 1 .. J - 1 loop
            if P (I) /= P (J) and then Same_Application (T, A, P, I, J) then
               return (I, J, 0);
            end if;
            pragma
              Loop_Invariant
                (for all K in 1 .. I =>
                   (if Same_Application (T, A, P, K, J) then P (K) = P (J)));
         end loop;
         pragma
           Loop_Invariant
             (for all D in 1 .. J =>
                (for all K in 1 .. D - 1 =>
                   (if Same_Application (T, A, P, K, D) then P (K) = P (D))));
      end loop;
      return (0, 0, 0);
   end Choose;

   function Discrete (N : Natural) return Partition
   with
     Pre  => N <= SAT.Max_Variables,
     Post =>
       Sized (Discrete'Result, N)
       and then (for all I in 1 .. N => Discrete'Result (I) = I)
   is
   begin
      return [for I in 1 .. N => I];
   end Discrete;

   --  Erase the larger of the two labels. If it leaves a hole,
   --  move the last label into it, keeping the numbering compact.
   function Renamed (V, X, Y, Limit : Positive) return Positive
   is (if V = Positive'Max (X, Y)
       then Positive'Min (X, Y)
       elsif V = Limit
       then Positive'Max (X, Y)
       else V)
   with
     Pre  => V <= Limit and X <= Limit and Y <= Limit and X /= Y,
     Post => Renamed'Result < Limit;

   function Bounded (P : Partition; Limit : Natural) return Boolean
   is (for all V of P => V <= Limit)
   with Ghost;

   function Merged (P : Partition; R : Pair; Limit : Natural) return Partition
   with
     Pre  =>
       P'First = 1
       and then P'Last >= 0
       and then Bounded (P, Limit)
       and then R.Left in P'Range
       and then R.Right in P'Range
       and then P (R.Left) /= P (R.Right)
       and then Limit >= 2,
     Post =>
       Sized (Merged'Result, P'Last)
       and then Bounded (Merged'Result, Limit - 1)
       and then (for all I in P'Range =>
                   Merged'Result (I)
                   = Renamed (P (I), P (R.Left), P (R.Right), Limit))
   is
   begin
      return
        [for I in P'Range => Renamed (P (I), P (R.Left), P (R.Right), Limit)];
   end Merged;

   --  The following recurrence specifies the result of all further
   --  merges. Only ghost code evaluates it recursively.
   function Closed
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      P            : Partition;
      Limit        : Natural) return Partition
   is (declare
         R : constant Pair := Choose (T, A, E, Fixed, Model, P);
       begin
         (if R.Left = 0
          then P
          else
            Closed (T, A, E, Fixed, Model, Merged (P, R, Limit), Limit - 1)))
   with
     Ghost,
     Subprogram_Variant => (Decreases => Limit),
     Pre                =>
       Input (T, A, E, Fixed, Model)
       and then Sized (P, T'Last)
       and then Bounded (P, Limit),
     Post               => Sized (Closed'Result, T'Last);

   function Saturate
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment) return Partition
   with
     Pre  => Input (T, A, E, Fixed, Model),
     Post =>
       Sized (Saturate'Result, T'Last)
       and then Bounded (Saturate'Result, T'Last)
       and then Congruent (T, A, Saturate'Result)
       and then Equalities (E, Fixed, Model, Saturate'Result)
       and then Saturate'Result
                = Closed (T, A, E, Fixed, Model, Discrete (T'Last), T'Last)
   is
      Limit : Natural := T'Last;
      P     : Partition := Discrete (T'Last);
      R     : Pair;
   begin
      loop
         pragma Loop_Invariant (Limit <= T'Last and Bounded (P, Limit));
         pragma
           Loop_Invariant
             (Closed (T, A, E, Fixed, Model, P, Limit)
                = Closed (T, A, E, Fixed, Model, Discrete (T'Last), T'Last));
         pragma Loop_Variant (Decreases => Limit);
         R := Choose (T, A, E, Fixed, Model, P);
         if R.Left = 0 then
            return P;
         end if;
         P := Merged (P, R, Limit);
         Limit := Limit - 1;
      end loop;
   end Saturate;

   function Decide
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      P            : Partition) return Result
   with
     Pre  =>
       Input (T, A, E, Fixed, Model)
       and then Sized (P, T'Last)
       and then Congruent (T, A, P)
       and then Equalities (E, Fixed, Model, P),
     Post =>
       (Decide'Result.Term_Count = T'Last
        and then Decide'Result.Atom_Count = E'Last
        and then Decide'Result.Classes = P
        and then (for all I in E'Range =>
                    (if Decide'Result.Conflict (I)
                     then Fixed (I) and not Decide'Result.Consistent))
        and then (if Decide'Result.Consistent
                  then Realizes (T, A, E, Fixed, Model, Decide'Result.Classes)
                  else
                    (for all I in E'Range =>
                       (if Fixed (I) and Model (I)
                        then Decide'Result.Conflict (I)))
                    and then (for some I in E'Range =>
                                Decide'Result.Conflict (I)
                                and not Model (I)
                                and P (E (I).Left) = P (E (I).Right))))
   is
      Failed : Natural := 0;
   begin
      for I in E'Range loop
         if Fixed (I)
           and then not Model (I)
           and then P (E (I).Left) = P (E (I).Right)
         then
            Failed := I;
            exit;
         end if;
         pragma Loop_Invariant (Failed = 0);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if Fixed (J)
                 then (P (E (J).Left) = P (E (J).Right)) = Model (J)));
      end loop;
      return R : Result (T'Last, E'Last) do
         R.Classes := P;
         R.Consistent := Failed = 0;
         R.Conflict :=
           [for I in E'Range =>
              Failed /= 0
              and then Fixed (I)
              and then (Model (I) or I = Failed)];
      end return;
   end Decide;

   function Check
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment) return Result
   is (Decide
         (Terms,
          Arguments,
          Atoms,
          Fixed,
          Model,
          Saturate (Terms, Arguments, Atoms, Fixed, Model)));

   --  Every equality in P must also hold in Q.
   function Refines (P, Q : Partition) return Boolean
   is (for all I in P'Range =>
         (for all J in P'Range => (if P (I) = P (J) then Q (I) = Q (J))))
   with Ghost, Pre => P'First = Q'First and then P'Last = Q'Last;

   --  Relabeling identifies exactly the two requested classes.
   procedure Merge_Refines (P, Q : Partition; R : Pair; Limit : Natural)
   with
     Ghost,
     Pre  =>
       P'First = 1
       and then P'Last >= 0
       and then Bounded (P, Limit)
       and then R.Left in P'Range
       and then R.Right in P'Range
       and then P (R.Left) /= P (R.Right)
       and then Limit >= 2
       and then Sized (Q, P'Last)
       and then Refines (P, Q)
       and then Q (R.Left) = Q (R.Right),
     Post => Refines (Merged (P, R, Limit), Q)
   is
      M : constant Partition := Merged (P, R, Limit);
      X : constant Positive := P (R.Left);
      Y : constant Positive := P (R.Right);
   begin
      for I in P'Range loop
         for J in P'Range loop
            if M (I) = M (J) and P (I) /= P (J) then
               pragma
                 Assert
                   ((P (I) = X and P (J) = Y) or (P (I) = Y and P (J) = X));
               pragma Assert (Q (I) = Q (J));
            end if;
            pragma
              Loop_Invariant
                (for all K in 1 .. J => (if M (I) = M (K) then Q (I) = Q (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. I =>
                (for all K in P'Range =>
                   (if M (H) = M (K) then Q (H) = Q (K))));
      end loop;
   end Merge_Refines;

   procedure Lift
     (T : Term_Array; A : Argument_Array; P, Q : Partition; I, J : Positive)
   with
     Ghost,
     Pre  =>
       DAG (T, A)
       and then Sized (P, T'Last)
       and then Sized (Q, T'Last)
       and then I <= T'Last
       and then J <= T'Last
       and then Refines (P, Q)
       and then Same_Application (T, A, P, I, J),
     Post => Same_Application (T, A, Q, I, J)
   is
      X : constant Natural := Base (T, I);
      Y : constant Natural := Base (T, J);
   begin
      for K in X + 1 .. T (I).Last loop
         pragma Assert (P (A (K)) = P (A (Y + (K - X))));
         pragma Assert (Q (A (K)) = Q (A (Y + (K - X))));
         pragma
           Loop_Invariant
             (for all D in X + 1 .. K => Q (A (D)) = Q (A (Y + (D - X))));
      end loop;
   end Lift;

   --  A partition respecting the equations and congruence cannot
   --  distinguish any pair identified by the closure algorithm.
   procedure Least
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      P, Q         : Partition;
      Limit        : Natural)
   with
     Ghost,
     Subprogram_Variant => (Decreases => Limit),
     Pre                =>
       Input (T, A, E, Fixed, Model)
       and then Sized (P, T'Last)
       and then Bounded (P, Limit)
       and then Sized (Q, T'Last)
       and then Congruent (T, A, Q)
       and then Equalities (E, Fixed, Model, Q)
       and then Refines (P, Q),
     Post               =>
       Refines (Closed (T, A, E, Fixed, Model, P, Limit), Q);

   procedure Least
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      P, Q         : Partition;
      Limit        : Natural)
   is
      R : constant Pair := Choose (T, A, E, Fixed, Model, P);
   begin
      if R.Left /= 0 then
         if R.Source = 0 then
            Lift (T, A, P, Q, R.Left, R.Right);
         end if;
         pragma Assert (Q (R.Left) = Q (R.Right));
         Merge_Refines (P, Q, R, Limit);
         Least (T, A, E, Fixed, Model, Merged (P, R, Limit), Q, Limit - 1);
      end if;
   end Least;

   procedure Completeness
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Candidate    : Partition)
   is
      R : constant Result := Check (Terms, Arguments, Atoms, Fixed, Model);
   begin
      if not R.Consistent
        and then Realizes
                   (Terms, Arguments, Atoms, R.Conflict, Model, Candidate)
      then
         pragma Assert (Equalities (Atoms, Fixed, Model, Candidate));
         Least
           (Terms,
            Arguments,
            Atoms,
            Fixed,
            Model,
            Discrete (Terms'Last),
            Candidate,
            Terms'Last);
         pragma Assert (Refines (R.Classes, Candidate));
         pragma
           Assert
             (for all I in Atoms'Range =>
                (if R.Conflict (I) and not Model (I)
                 then
                   R.Classes (Atoms (I).Left) /= R.Classes (Atoms (I).Right)));
      end if;
   end Completeness;
end SMT.EUF;
