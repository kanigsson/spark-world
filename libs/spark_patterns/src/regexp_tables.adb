with Regexp_Subsets; use Regexp_Subsets;

package body Regexp_Tables
  with SPARK_Mode
is
   function Suitable (Code : Symbols; A : Alphabet; V : Images) return Boolean
   is (Bounded (Code)
       and then A.Upper = Code'Length / Width
       and then Fits (V, Code))
   with Ghost => Static;

   function Successor
     (Code : Symbols; A : Alphabet; X : Frontier; K : Index) return Frontier
   is ([for B in 0 .. A.Upper =>
          Intersect
            (Eligible (Project (Code, X, B), X (0) (0)), A.Value (K, B))])
   with Ghost => Static, Pre => Fits (Code, X) and then A.Upper = X'Last;

   function Correct
     (Code : Symbols;
      A    : Alphabet;
      V    : Images;
      I    : State_Id;
      K    : Index;
      J    : State_Id) return Boolean
   is (J <= V.Last
       and then Same
                  (View (V.Rows, J), Successor (Code, A, View (V.Rows, I), K)))
   with
     Ghost    => Static,
     Pre      => Suitable (Code, A, V) and then I <= V.Last,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Final_OK
     (Code : Symbols; V : Images; I : State_Id; Stop : Boolean) return Boolean
   is (Stop = Accepting (Code, View (V.Rows, I)))
   with
     Ghost    => Static,
     Pre      => Fits (V, Code) and then I <= V.Last,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Explain_Final
     (Code : Symbols; V : Images; I : State_Id; Stop : Boolean)
   with
     Ghost => Static,
     Pre   => Fits (V, Code) and then I <= V.Last,
     Post  =>
       Final_OK (Code, V, I, Stop)
       = (Stop = Accepting (Code, View (V.Rows, I)))
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Final_OK);
   begin
      null;
   end Explain_Final;

   function Row
     (P : Program; Code : Symbols; A : Alphabet; V : Images; I : State_Id)
      return Boolean
   is (Final_OK (Code, V, I, P.Stop (I))
       and then (for all K in 0 .. P.Columns =>
                   Correct (Code, A, V, I, K, Edge (P, I, K))))
   with
     Ghost => Static,
     Pre   =>
       Suitable (Code, A, V) and then I <= P.States and then I <= V.Last;

   --  Keep the quantifiers out of the proof of the inner loop.
   function Complete
     (P : Program; Code : Symbols; A : Alphabet; V : Images; N : Natural)
      return Boolean
   is (for all H in 0 .. N - 1 => Row (P, Code, A, V, H))
   with
     Ghost    => Static,
     Pre      =>
       Suitable (Code, A, V)
       and then V.Last = P.States
       and then N <= P.States + 1,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Certificate
     (P : Program; Code : Symbols; A : Alphabet; V : Images) return Boolean
   is (P.States > 0
       and then P.States = V.Last
       and then P.Columns = A.Last
       and then P.Map = A.Map
       and then Initialized (V, Code)
       and then Complete (P, Code, A, V, P.States + 1))
   with Ghost => Static, Pre => Suitable (Code, A, V);

   --  Read the certificate at a single row. Instantiate the two
   --  quantifiers before reasoning about the selected transition or
   --  the final state of a possibly long input.
   procedure Read_Row
     (P : Program; Code : Symbols; A : Alphabet; V : Images; I : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Suitable (Code, A, V)
       and then Certificate (P, Code, A, V)
       and then I <= P.States,
     Post  => Row (P, Code, A, V, I)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Complete);
   begin
      null;
   end Read_Row;

   function Compiled (P : Program; Code : Symbols) return Boolean
   is (if P.States = 0
       then Same_Code (P.Code, Code)
       else
         Bounded (Code)
         and then Certificate
                    (P,
                     Code,
                     Partition (Code),
                     Discover (Code, Partition (Code))));

   function Direct (Code : Symbols) return Program
   is ((0,
        0,
        Code'Length,
        False,
        [others => 0],
        [others => False],
        Code,
        [others => [others => 0]]))
   with
     Pre  => Code'First = 1 and Code'Last >= 0,
     Post =>
       (Static =>
          Direct'Result.States = 0
          and then Safe (Direct'Result)
          and then Compiled (Direct'Result, Code));

   procedure Lemma_Edge
     (Code         : Symbols;
      A            : Alphabet;
      V            : Images;
      I            : State_Id;
      K            : Index;
      J            : State_Id;
      Next, Target : Frontier)
   with
     Ghost => Static,
     Pre   =>
       Suitable (Code, A, V)
       and then I <= V.Last
       and then J <= V.Last
       and then Targets (Code, View (V.Rows, I), Next)
       and then Intersection (Next, A, K, Target)
       and then Same (View (V.Rows, J), Target),
     Post  => Correct (Code, A, V, I, K, J)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Correct);
      Dest : constant Frontier := Successor (Code, A, View (V.Rows, I), K);
   begin
      pragma
        Assert (for all B in 0 .. A.Upper => Identical (Dest (B), Target (B)));
      pragma Assert (Same (Dest, Target));
   end Lemma_Edge;

   procedure Safe_Row
     (P : Program; Code : Symbols; A : Alphabet; V : Images; I : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Suitable (Code, A, V)
       and then I <= P.States
       and then P.States = V.Last
       and then Row (P, Code, A, V, I),
     Post  => (for all K in 0 .. P.Columns => Edge (P, I, K) <= P.States)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Correct);
   begin
      null;
   end Safe_Row;

   procedure Lemma_Safe (P : Program; Code : Symbols; A : Alphabet; V : Images)
   with
     Ghost => Static,
     Pre   =>
       Suitable (Code, A, V)
       and then Represents (A, Code)
       and then Certificate (P, Code, A, V)
       and then not P.Stop (0)
       and then (for all K in 0 .. P.Columns => Edge (P, 0, K) = 0),
     Post  => Safe (P)
   is
   begin
      pragma Assert (for all C in Character => P.Map (C) <= P.Columns);
      for I in 0 .. P.States loop
         Read_Row (P, Code, A, V, I);
         Safe_Row (P, Code, A, V, I);
         pragma
           Loop_Invariant
             (for all J in 0 .. I =>
                (for all K in 0 .. P.Columns => Edge (P, J, K) <= P.States));
      end loop;
   end Lemma_Safe;

   --  The inner loop writes only row I. Use the frame condition
   --  to transport the already verified prefix to the new table.
   procedure Preserve
     (Before, P : Program;
      Code      : Symbols;
      A         : Alphabet;
      V         : Images;
      I         : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Suitable (Code, A, V)
       and then Before.States = V.Last
       and then P.States = V.Last
       and then Before.Columns = A.Last
       and then P.Columns = A.Last
       and then I <= V.Last
       and then (if I > 0 then Complete (Before, Code, A, V, I))
       and then Row (P, Code, A, V, I)
       and then (for all H in 0 .. I - 1 =>
                   Before.Stop (H) = P.Stop (H)
                   and then (for all K in 0 .. A.Last =>
                               Edge (Before, H, K) = Edge (P, H, K))),
     Post  => Complete (P, Code, A, V, I + 1)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Complete);
   begin
      null;
   end Preserve;

   --  Materialize a compact matrix only when every edge has a destination
   --  with exactly the required set of positions. Store a byte per edge
   --  unless there are more than 255 non-dead states.
   function Materialize
     (Code : Symbols; A : Alphabet; V : Images) return Program
   with
     Pre  => Bounded (Code) and then Fits (V, Code) and then A.Upper = V.Upper,
     Post =>
       (Static =>
          Safe (Materialize'Result)
          and then (if Materialize'Result.States = 0
                    then Compiled (Materialize'Result, Code)
                    else Certificate (Materialize'Result, Code, A, V)));
   pragma
     Precondition
       (Static => Represents (A, Code) and then Initialized (V, Code));

   function Materialize
     (Code : Symbols; A : Alphabet; V : Images) return Program
   is
      P            : Program :=
        (if V.Last <= Index'Last
         then
           (V.Last,
            A.Last,
            0,
            False,
            A.Map,
            [others => False],
            [],
            [others => [others => 0]])
         else
           (V.Last,
            A.Last,
            0,
            True,
            A.Map,
            [others => False],
            [],
            [others => [others => 0]]));
      Before       : Program (V.Last, A.Last, 0, V.Last > Index'Last)
      with Ghost => Static;
      Next, Target : Frontier (0 .. V.Upper);
      J            : Natural;
   begin
      if V.Last = 0 then
         return Direct (Code);
      end if;
      for I in 0 .. V.Last loop
         Before := P;
         Transitions (Code, V, I, Next, P.Stop (I));
         Explain_Final (Code, V, I, P.Stop (I));
         pragma Assert (Static => Final_OK (Code, V, I, P.Stop (I)));
         for K in 0 .. A.Last loop
            pragma
              Loop_Invariant
                (P.States = V.Last
                   and P.Columns = A.Last
                   and P.Wide = (V.Last > Index'Last));
            pragma
              Loop_Invariant
                (Static =>
                   (for all H in 0 .. K - 1 =>
                      Correct (Code, A, V, I, H, Edge (P, I, H))));
            pragma
              Loop_Invariant
                (Static =>
                   (for all H in 0 .. I - 1 =>
                      (for all L in 0 .. A.Last =>
                         Edge (P, H, L) = Edge (P'Loop_Entry, H, L))));
            Filter (Next, A, K, Target);
            J := Lookup (V.Rows, V.Last, Target);
            if J > V.Last then
               return Direct (Code);
            end if;
            Lemma_Edge (Code, A, V, I, K, J, Next, Target);
            if P.Wide then
               P.Wide_Edges (I, K) := J;
            else
               P.Edges (I, K) := J;
            end if;
         end loop;
         pragma Assert (Static => Row (P, Code, A, V, I));
         Preserve (Before, P, Code, A, V, I);
         pragma
           Loop_Invariant
             (P.States = V.Last
                and P.Columns = A.Last
                and P.Wide = (V.Last > Index'Last));
         pragma Loop_Invariant (Static => P.Map = A.Map);
         pragma Loop_Invariant (Static => Complete (P, Code, A, V, I + 1));
      end loop;
      pragma Assert (Static => Certificate (P, Code, A, V));
      if P.Stop (0) or else (for some K in 0 .. A.Last => Edge (P, 0, K) /= 0)
      then
         return Direct (Code);
      end if;
      Lemma_Safe (P, Code, A, V);
      return P;
   end Materialize;

   function Build (Code : Symbols) return Program is
   begin
      if not Bounded (Code)
        or else (Code'Length >= Width and then Linear (Code))
      then
         return Direct (Code);
      end if;
      declare
         A : constant Alphabet := Partition (Code);
         V : constant Images := Discover (Code, A);
      begin
         return Materialize (Code, A, V);
      end;
   end Build;

   function State (P : Program; Text : String; N : Natural) return State_Id
   is (if N = 0
       then 1
       else
         Edge (P, State (P, Text, N - 1), P.Map (Text (Text'First + (N - 1)))))
   with
     Ghost              => Static,
     Pre                =>
       Safe (P) and then P.States > 0 and then N <= Text'Length,
     Post               => State'Result <= P.States,
     Subprogram_Variant => (Decreases => N);

   function Result (P : Program; Text : String) return Boolean
   is (if P.States = 0
       then Language (P.Code, Text)
       else P.Stop (State (P, Text, Text'Length)));

   procedure Lemma_Dead (P : Program; Text : String; N : Natural)
   with
     Ghost => Static,
     Pre   =>
       Safe (P)
       and then P.States > 0
       and then N <= Text'Length
       and then State (P, Text, N) = 0,
     Post  => not Result (P, Text)
   is
   begin
      for I in N .. Text'Length loop
         pragma Loop_Invariant (State (P, Text, I) = 0);
      end loop;
   end Lemma_Dead;

   function Run (P : Program; Text : String) return Boolean is
      Q : State_Id := 1;
   begin
      if P.States = 0 then
         return Simulate (P.Code, Text);
      end if;
      for I in 1 .. Text'Length loop
         Q := Edge (P, Q, P.Map (Text (Text'First + (I - 1))));
         if Q = 0 then
            Lemma_Dead (P, Text, I);
            return False;
         end if;
         pragma Loop_Invariant (Static => Q = State (P, Text, I));
      end loop;
      return P.Stop (Q);
   end Run;

   procedure Lemma_Transition
     (P    : Program;
      Code : Symbols;
      A    : Alphabet;
      V    : Images;
      I    : State_Id;
      C    : Character)
   with
     Ghost => Static,
     Pre   =>
       Safe (P)
       and then Suitable (Code, A, V)
       and then Represents (A, Code)
       and then Certificate (P, Code, A, V)
       and then I <= P.States,
     Post  =>
       Same
         (View (V.Rows, Edge (P, I, P.Map (C))),
          Move (Code, View (V.Rows, I), C))
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Correct);
      D    : constant State_Id := Edge (P, I, P.Map (C));
      X    : constant Frontier := View (V.Rows, I);
      Y    : constant Frontier := View (V.Rows, D);
      Next : constant Frontier := Move (Code, X, C);
   begin
      Read_Row (P, Code, A, V, I);
      pragma Assert (Same (View (A.Value, P.Map (C)), Column (Code, C)));
      pragma Assert (Same (Y, Successor (Code, A, X, P.Map (C))));
      for B in X'Range loop
         pragma
           Assert
             (Identical (View (A.Value, P.Map (C)) (B), Column (Code, C) (B)));
         pragma
           Assert (Identical (A.Value (P.Map (C), B), Letters (Code, C, B)));
         pragma Assert (Identical (Next (B), Delta_Word (Code, X, C, B)));
         pragma Assert (Identical (Y (B), Next (B)));
         pragma
           Loop_Invariant (for all L in 0 .. B => Identical (Y (L), Next (L)));
      end loop;
   end Lemma_Transition;

   procedure Lemma_Language (P : Program; Code : Symbols; Text : String) is
   begin
      if P.States > 0 then
         declare
            A : constant Alphabet := Partition (Code);
            V : constant Images := Discover (Code, A);
         begin
            pragma Assert (Certificate (P, Code, A, V));
            for N in 0 .. Text'Length loop
               if N /= 0 then
                  Lemma_Transition
                    (P,
                     Code,
                     A,
                     V,
                     State (P, Text, N - 1),
                     Text (Text'First + (N - 1)));
               end if;
               pragma
                 Loop_Invariant
                   (Same
                      (View (V.Rows, State (P, Text, N)),
                       Reached (Code, Text, N)));
            end loop;
            Read_Row (P, Code, A, V, State (P, Text, Text'Length));
            Explain_Final
              (Code,
               V,
               State (P, Text, Text'Length),
               P.Stop (State (P, Text, Text'Length)));
         end;
      end if;
   end Lemma_Language;
end Regexp_Tables;
