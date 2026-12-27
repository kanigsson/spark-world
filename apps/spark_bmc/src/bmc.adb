package body BMC
  with SPARK_Mode
is
   --  Base is the index of the constant wire of J's frame.
   function Base (S : Circuit; J : Cells) return Cells
   is (J - (J - 1) mod (S.Last + 1))
   with
     Post =>
       Base'Result <= J
       and then J <= Base'Result + S.Last
       and then (Base'Result = 1 or else Base'Result > S.Last + 1);

   function Wire (B : Cells; X : Signal) return Literal
   is (if X mod 2 = 0 then B + X / 2 else -(B + X / 2));

   function Consistent (S : Circuit; T : Assignment; J : Cells) return Boolean
   is (declare
         B : constant Cells := Base (S, J);
       begin
         (if J = B
          then not T (J)
          else
            (declare
               N : constant Node := S.Nodes (J - B);
             begin
               (case N.What is
                  when Input => True,
                  when Gate  =>
                    T (J)
                    = (Holds (Wire (B, N.Left), T)
                       and Holds (Wire (B, N.Right), T)),
                  when Latch =>
                    (if B = 1
                     then N.Initial = Unknown or T (J) = (N.Initial = One)
                     else
                       T (J) = Holds (Wire (B - S.Last - 1, N.Next), T))))));

   function Target (S : Circuit; N : Cells) return Literal
   is (Wire (N - S.Last, S.Bad))
   with Pre => Valid (S) and then N > S.Last, Post => abs Target'Result <= N;

   function Counterexample (S : Circuit; T : Assignment) return Boolean
   is (Holds (Target (S, T'Last), T)
       and then (for all J in T'Range => Consistent (S, T, J)));

   --  Each cell costs three clauses. Copies use the two implications
   --  and a tautology. Free cells copy themselves. Constants use a
   --  complementary pair around X to force it as soon as wire 1 is
   --  fixed, while retaining the same layout for every row.
   subtype Row is Literal_Array (1 .. 7);
   function Copy (J : Cells; X : Literal) return Row
   is ([-J, X, J, -X, J, -J, J]);
   function Force (X : Literal) return Row
   is ([X, 1, X, -1, X, 1, -1]);
   function Conjunction (J : Cells; A, B : Literal) return Row
   is ([-J, A, -J, B, J, -A, -B]);

   function Encode (S : Circuit; J : Cells) return Row
   is (declare
         B : constant Cells := Base (S, J);
       begin
         (if J = B
          then Force (-J)
          else
            (declare
               N : constant Node := S.Nodes (J - B);
             begin
               (case N.What is
                  when Input => Copy (J, J),
                  when Gate  =>
                    Conjunction (J, Wire (B, N.Left), Wire (B, N.Right)),
                  when Latch =>
                    (if B > 1
                     then Copy (J, Wire (B - S.Last - 1, N.Next))
                     else
                       (case N.Initial is
                          when Zero    => Force (-J),
                          when One     => Force (J),
                          when Unknown => Copy (J, J)))))))
   with Pre => Valid (S), Post => (for all L of Encode'Result => abs L <= J);

   function Matches (R : Row; T : Assignment) return Boolean
   is ((Holds (R (1), T) or Holds (R (2), T))
       and (Holds (R (3), T) or Holds (R (4), T))
       and (Holds (R (5), T) or Holds (R (6), T) or Holds (R (7), T)))
   with Ghost, Pre => (for all X of R => abs X in T'Range);

   procedure Cell_Lemma (S : Circuit; T : Assignment; J : Cells)
   with
     Ghost,
     Pre  =>
       Valid (S)
       and then T'First = 1
       and then J <= T'Last
       and then T'Last <= Max_Cells
       and then T'Last mod (S.Last + 1) = 0,
     Post => Matches (Encode (S, J), T) = Consistent (S, T, J);
   procedure Cell_Lemma (S : Circuit; T : Assignment; J : Cells) is null;

   function Stop (C : Positive) return Positive
   is (7
       * ((C - 1) / 3)
       + (case (C - 1) mod 3 is
            when 0      => 2,
            when 1      => 4,
            when others => 7))
   with Pre => C <= 3 * Max_Cells;
   function Bounds (N : Cells) return End_Array
   with
     Post =>
       Bounds'Result'First = 1
       and then Bounds'Result'Last = 3 * N + 1
       and then Bounds'Result (3 * N + 1) = 7 * N + 1
       and then (for all C in 1 .. 3 * N =>
                   Bounds'Result (C) = Stop (C)
                   and Bounds'Result (C) <= 7 * N
                   and (if C > 1
                        then Bounds'Result (C - 1) <= Bounds'Result (C)))
   is
      E : End_Array (1 .. 3 * N + 1) := [others => 0];
   begin
      for C in 1 .. 3 * N loop
         E (C) := Stop (C);
         pragma
           Loop_Invariant
             (for all K in 1 .. C =>
                E (K) = Stop (K)
                and E (K) <= 7 * N
                and (if K > 1 then E (K - 1) <= E (K)));
      end loop;
      E (3 * N + 1) := 7 * N + 1;
      return E;
   end Bounds;

   function Encoded (S : Circuit; N : Cells; L : Literal_Array) return Boolean
   is (L'First = 1
       and then L'Last = 7 * N + 1
       and then (for all X of L => abs X <= N)
       and then L (L'Last) = Target (S, N)
       and then (for all J in 1 .. N =>
                   (for all I in 1 .. 7 =>
                      L (7 * J - 7 + I) = Encode (S, J) (I))))
   with Ghost, Pre => Valid (S) and then N > S.Last;

   function Formula (S : Circuit; N : Cells) return Literal_Array
   with
     Pre  => Valid (S) and then N > S.Last,
     Post => Encoded (S, N, Formula'Result)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Encode);
      L : Literal_Array (1 .. 7 * N + 1) := [others => 1];
   begin
      for J in 1 .. N loop
         L (7 * J - 6 .. 7 * J) := Encode (S, J);
         pragma Loop_Invariant (for all X of L => abs X <= N);
         pragma
           Loop_Invariant
             (for all K in 1 .. J =>
                (for all I in 1 .. 7 =>
                   L (7 * K - 7 + I) = Encode (S, K) (I)));
      end loop;
      L (L'Last) := Target (S, N);
      return L;
   end Formula;

   function Reachable (S : Circuit; Depth : Natural) return Boolean
   is (Has_Model
         (Formula (S, Length (S, Depth)),
          Bounds (Length (S, Depth)),
          Length (S, Depth)));

   function OK
     (L : Literal_Array; E : End_Array; T : Assignment; C : Positive)
      return Boolean
   is (for some I in Start (E, C) .. E (C) => Holds (L (I), T))
   with
     Ghost,
     Pre =>
       C in E'Range
       and then T'First = 1
       and then T'Last in Cells
       and then Valid (T'Last, L, E);

   procedure All_Clauses (L : Literal_Array; E : End_Array; T : Assignment)
   with
     Ghost,
     Pre  =>
       T'First = 1 and then T'Last in Cells and then Valid (T'Last, L, E),
     Post => Satisfies (L, E, T) = (for all C in E'Range => OK (L, E, T, C));
   procedure All_Clauses (L : Literal_Array; E : End_Array; T : Assignment)
   is null;

   procedure Equivalence
     (S : Circuit; T : Assignment; L : Literal_Array; E : End_Array)
   with
     Ghost,
     Pre  =>
       Valid (S)
       and then T'First = 1
       and then T'Last in Cells
       and then T'Last mod (S.Last + 1) = 0
       and then T'Last > S.Last
       and then L'First = 1
       and then E'First = 1
       and then Encoded (S, T'Last, L)
       and then E = Bounds (T'Last)
       and then Valid (T'Last, L, E),
     Post => Satisfies (L, E, T) = Counterexample (S, T)
   is
      --  Cell_Lemma has already proved the gate and latch cases. Here
      --  only the correspondence between rows and clause offsets matters.
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Consistent);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Encode);
   begin
      All_Clauses (L, E, T);
      for J in T'Range loop
         Cell_Lemma (S, T, J);
         pragma Assert (Start (E, 3 * J - 2) = 7 * J - 6);
         pragma Assert (E (3 * J - 2) = 7 * J - 5);
         pragma Assert (E (3 * J - 1) = 7 * J - 3);
         pragma Assert (E (3 * J) = 7 * J);
         pragma
           Assert
             (for all I in 1 .. 7 => L (7 * J - 7 + I) = Encode (S, J) (I));
         pragma
           Assert
             (Matches (Encode (S, J), T)
                = (OK (L, E, T, 3 * J - 2)
                   and OK (L, E, T, 3 * J - 1)
                   and OK (L, E, T, 3 * J)));
         pragma
           Assert
             (Consistent (S, T, J)
                = (for all C in 3 * J - 2 .. 3 * J => OK (L, E, T, C)));
         pragma Assert (if Satisfies (L, E, T) then Consistent (S, T, J));
         pragma
           Loop_Invariant
             (if Satisfies (L, E, T)
                then (for all K in 1 .. J => Consistent (S, T, K)));
         pragma
           Loop_Invariant
             (if Counterexample (S, T)
                then (for all C in 1 .. 3 * J => OK (L, E, T, C)));
      end loop;
      pragma Assert (Start (E, E'Last) = L'Last and E (E'Last) = L'Last);
      pragma Assert (L (L'Last) = Target (S, T'Last));
      pragma Assert (OK (L, E, T, E'Last) = Holds (Target (S, T'Last), T));
      pragma Assert (E'Last = 3 * T'Last + 1);
      pragma
        Assert
          (if Counterexample (S, T)
             then (for all C in E'Range => OK (L, E, T, C)));
      All_Clauses (L, E, T);
   end Equivalence;

   procedure Completeness (S : Circuit; Depth : Natural; T : Assignment) is
      L : constant Literal_Array := Formula (S, T'Last);
      E : constant End_Array := Bounds (T'Last);
   begin
      Equivalence (S, T, L, E);
      SAT.Completeness (L, E, T);
   end Completeness;

   procedure Query
     (S : Circuit; D : Natural; L : out Literal_Array; E : out End_Array)
   is
      N : constant Cells := Length (S, D);
   begin
      L := Formula (S, N);
      E := Bounds (N);
   end Query;

   procedure Validate
     (S        : Circuit;
      D        : Natural;
      Claim    : Verdict;
      T        : Assignment;
      Proof    : SAT.Proofs.Certificate;
      Accepted : out Boolean)
   is
      L : constant Literal_Array := Formula (S, T'Last);
      E : constant End_Array := Bounds (T'Last);
   begin
      Accepted := SAT.Proofs.Accepted (L, E, Claim, T, Proof);
      if Accepted and then Claim = Satisfiable then
         Equivalence (S, T, L, E);
      end if;
   end Validate;

   procedure Check_At
     (S : Circuit; D : Natural; Result : out Verdict; T : out Assignment)
   with
     Pre  =>
       Valid (S)
       and then Fits (S, D)
       and then T'First = 1
       and then T'Last = Length (S, D),
     Post =>
       (if Result = Satisfiable
        then Counterexample (S, T)
        else not Reachable (S, D))
   is
      L : constant Literal_Array := Formula (S, T'Last);
      E : constant End_Array := Bounds (T'Last);
   begin
      Solve (L, E, Result, T);
      if Result = Satisfiable then
         Equivalence (S, T, L, E);
      end if;
   end Check_At;

   procedure Check
     (S     : Circuit;
      Bound : Natural;
      Found : out Boolean;
      Depth : out Natural;
      Trace : out Assignment)
   is
      Result : Verdict;
   begin
      Trace := [others => False];
      for D in 0 .. Bound loop
         Check_At (S, D, Result, Trace (1 .. Length (S, D)));
         if Result = Satisfiable then
            Found := True;
            Depth := D;
            return;
         end if;
         pragma Loop_Invariant (for all K in 0 .. D => not Reachable (S, K));
      end loop;
      Found := False;
      Depth := Bound;
   end Check;
end BMC;
