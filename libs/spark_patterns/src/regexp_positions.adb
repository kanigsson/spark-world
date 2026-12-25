package body Regexp_Positions
  with SPARK_Mode
is
   pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Choose);
   pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Join);
   pragma
     Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Multiply);

   function Leaf (I : Positive; A : Frontier; B : Chunk) return Effect
   with
     Pre  => I / Width in A'Range,
     Inline,
     Post =>
       (Static =>
          not Leaf'Result.Nullable
          and Leaf'Result.Marked_Last = A (I / Width) (I mod Width)
          and Leaf'Result.Targets = Zero
          and (for all J in Bit =>
                 Leaf'Result.First (J) = (B * Width + J = I)))
   is
      R : Effect := (False, Zero, A (I / Width) (I mod Width), Zero);
   begin
      if I / Width = B then
         R.First (I mod Width) := True;
      end if;
      return R;
   end Leaf;

   function Equivalent (X, Y : Effect) return Boolean
   is (X.Nullable = Y.Nullable
       and X.Marked_Last = Y.Marked_Last
       and Identical (X.First, Y.First)
       and Identical (X.Targets, Y.Targets))
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   --  Appending a leaf can set only its own bit in this projection.
   --  In other chunks it changes only the two Boolean properties.
   procedure Append
     (Term : in out Effect;
      I    : Positive;
      A    : Frontier;
      B    : Chunk;
      Q    : Multiplier)
   with
     Inline,
     Pre  => I / Width in A'Range,
     Post =>
       (Static =>
          Equivalent (Term, Join (Term'Old, Multiply (Leaf (I, A, B), Q))))
   is
      Active   : constant Boolean := A (I / Width) (I mod Width);
      Optional : constant Boolean := Q in Star | Maybe;
      Original : constant Effect := Term
      with Ghost => Static;
      Expected : constant Effect := Join (Term, Multiply (Leaf (I, A, B), Q))
      with Ghost => Static;
   begin
      if I / Width = B then
         if Term.Nullable then
            Term.First (I mod Width) := True;
         end if;
         if Term.Marked_Last or (Active and Q in Star | Plus) then
            Term.Targets (I mod Width) := True;
         end if;
      end if;
      Term.Marked_Last := Active or (Optional and Term.Marked_Last);
      Term.Nullable := Optional and Term.Nullable;
      pragma
        Assert
          (Static =>
             (for all J in Bit =>
                Term.First (J)
                = (Original.First (J)
                   or (Original.Nullable and B * Width + J = I))));
      pragma
        Assert
          (Static =>
             (for all J in Bit =>
                Term.Targets (J)
                = (Original.Targets (J)
                   or ((Original.Marked_Last or (Active and Q in Star | Plus))
                       and B * Width + J = I))));
      pragma
        Assert
          (Static =>
             Term.Marked_Last = Expected.Marked_Last
             and Term.Nullable = Expected.Nullable);
      pragma
        Assert
          (Static =>
             (for all J in Bit => Term.First (J) = Expected.First (J)));
      pragma
        Assert
          (Static =>
             (for all J in Bit => Term.Targets (J) = Expected.Targets (J)));
      pragma Assert (Static => Identical (Term.First, Expected.First));
      pragma Assert (Static => Identical (Term.Targets, Expected.Targets));
   end Append;

   type Fragment is record
      Value   : Effect;
      Through : Natural;
   end record;

   function Same (X, Y : Fragment) return Boolean
   is (X.Through = Y.Through
       and X.Value.Nullable = Y.Value.Nullable
       and X.Value.Marked_Last = Y.Value.Marked_Last
       and Identical (X.Value.First, Y.Value.First)
       and Identical (X.Value.Targets, Y.Value.Targets))
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   --  The grammar folds products within sums. Through includes the
   --  closing delimiter, whose multiplier applies to the entire sum.
   function Denotation
     (Code      : Symbols;
      A         : Frontier;
      B         : Chunk;
      Offset    : Natural;
      Sum, Term : Effect) return Fragment
   with
     Ghost              => Static,
     Pre                =>
       Fits (Code, A) and B in A'Range and Offset <= Code'Length,
     Post               => Denotation'Result.Through in Offset .. Code'Length,
     Subprogram_Variant => (Increases => Offset);

   function Denotation
     (Code      : Symbols;
      A         : Frontier;
      B         : Chunk;
      Offset    : Natural;
      Sum, Term : Effect) return Fragment
   is (if Offset = Code'Length
       then (Choose (Sum, Term), Offset)
       else
         (declare
            I : constant Positive := Offset + 1;
            T : constant Symbol := Code (I);
          begin
            (case T.Op is
               when Letter =>
                 Denotation
                   (Code,
                    A,
                    B,
                    I,
                    Sum,
                    Join (Term, Multiply (Leaf (I, A, B), T.Repeat))),
               when Open   =>
                 (declare
                    Child : constant Fragment :=
                      Denotation (Code, A, B, I, None, Epsilon);
                  begin
                    Denotation
                      (Code,
                       A,
                       B,
                       Child.Through,
                       Sum,
                       Join (Term, Child.Value))),
               when Close  => (Multiply (Choose (Sum, Term), T.Repeat), I),
               when Bar    =>
                 Denotation (Code, A, B, I, Choose (Sum, Term), Epsilon))));

   function Group
     (Code : Symbols; A : Frontier; B : Chunk; Offset : Natural)
      return Fragment
   with
     Pre                =>
       Fits (Code, A) and B in A'Range and Offset <= Code'Length,
     Post               => Group'Result.Through in Offset .. Code'Length,
     Subprogram_Variant => (Increases => Offset);
   pragma
     Postcondition
       (Static =>
          Same (Group'Result, Denotation (Code, A, B, Offset, None, Epsilon)));

   function Group
     (Code : Symbols; A : Frontier; B : Chunk; Offset : Natural)
      return Fragment
   is
      Sum  : Effect := None;
      Term : Effect := Epsilon;
      I    : Natural := Offset;
   begin
      while I < Code'Length loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I in Offset .. Code'Length);
         pragma
           Loop_Invariant
             (Static =>
                Same
                  (Denotation (Code, A, B, Offset, None, Epsilon),
                   Denotation (Code, A, B, I, Sum, Term)));
         I := I + 1;
         case Code (I).Op is
            when Letter =>
               Append (Term, I, A, B, Code (I).Repeat);

            when Open   =>
               declare
                  G : constant Fragment := Group (Code, A, B, I);
               begin
                  Term := Join (Term, G.Value);
                  I := G.Through;
               end;

            when Close  =>
               return (Multiply (Choose (Sum, Term), Code (I).Repeat), I);

            when Bar    =>
               Sum := Choose (Sum, Term);
               Term := Epsilon;
         end case;
         pragma
           Assert
             (Static =>
                Same
                  (Denotation (Code, A, B, Offset, None, Epsilon),
                   Denotation (Code, A, B, I, Sum, Term)));
      end loop;
      pragma Assert (Static => I = Code'Length);
      pragma
        Assert
          (Static =>
             Denotation (Code, A, B, I, Sum, Term) = (Choose (Sum, Term), I));
      return (Choose (Sum, Term), I);
   end Group;

   function Project (Code : Symbols; A : Frontier; B : Chunk) return Effect
   is (Group (Code, A, B, 0).Value);

   function Letters (Code : Symbols; C : Character; B : Chunk) return Mask is
      R : Mask := Zero;
   begin
      for J in Bit loop
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Bit =>
                   R (K) = (K < J and Test (Code, C, B, K))));
         exit when B * Width + J > Code'Last;
         if Test (Code, C, B, J) then
            R (J) := True;
         end if;
      end loop;
      return R;
   end Letters;

   function Move (Code : Symbols; A : Frontier; C : Character) return Frontier
   is
   begin
      return R : Frontier (A'Range) := [others => Zero] do
         for B in A'Range loop
            R (B) := Delta_Word (Code, A, C, B);
            pragma
              Loop_Invariant
                (Static =>
                   (for all K in A'First .. B =>
                      Identical (R (K), Delta_Word (Code, A, C, K))));
         end loop;
      end return;
   end Move;

   procedure Lemma_Step
     (Code : Symbols; Text : String; N : Positive; A : Frontier)
   with
     Ghost => Static,
     Pre   =>
       Fits (Code, A)
       and then N <= Text'Length
       and then Same (A, Reached (Code, Text, N - 1)),
     Post  =>
       Same
         (Move (Code, A, Text (Text'First + (N - 1))), Reached (Code, Text, N))
   is
   begin
      pragma Assert (A'First = Reached (Code, Text, N - 1)'First);
      pragma Assert (A'Last = Reached (Code, Text, N - 1)'Last);
   end Lemma_Step;

   --  With no alternatives or groups, one left-to-right pass computes
   --  all follow edges from A. Pending at I means an active position
   --  is followed only by optional letters up to and including I.
   function Flat (Code : Symbols) return Boolean
   is (Code'Length > 0 and then (for all T of Code => T.Op = Letter));

   function Mark (A : Frontier; I : Natural) return Boolean
   is (A (I / Width) (I mod Width))
   with Ghost => Static, Pre => I / Width in A'Range;

   function Pending (Code : Symbols; A : Frontier; I : Natural) return Boolean
   is (Mark (A, I)
       or else (I > 0
                and then Code (I).Repeat in Star | Maybe
                and then Pending (Code, A, I - 1)))
   with
     Ghost              => Static,
     Pre                => Fits (Code, A) and then I <= Code'Length,
     Subprogram_Variant => (Decreases => I);

   function Candidate
     (Code : Symbols; A : Frontier; I : Natural) return Boolean
   is (I > 0
       and then (Pending (Code, A, I - 1)
                 or else (Mark (A, I) and Code (I).Repeat in Star | Plus)))
   with Ghost => Static, Pre => Fits (Code, A) and then I <= Code'Length;

   --  Fix one bit of the projection. Carrying Pending across a letter
   --  accounts for both the start marker and all other incoming edges.
   procedure Flat_Effect (Code : Symbols; A : Frontier; I : Natural)
   with
     Ghost => Static,
     Pre   => Fits (Code, A) and then Flat (Code) and then I <= Code'Length,
     Post  =>
       (declare
          E : constant Effect := Project (Code, A, I / Width);
        begin
          Final (E, A (0) (0)) = Pending (Code, A, Code'Length)
          and then Eligible (E, A (0) (0)) (I mod Width)
                   = Candidate (Code, A, I))
   is
      B    : constant Chunk := I / Width;
      J    : constant Bit := I mod Width;
      Part : Effect := Epsilon;
   begin
      for K in 0 .. Code'Length loop
         pragma
           Loop_Invariant
             (Same
                (Denotation (Code, A, B, 0, None, Epsilon),
                 Denotation (Code, A, B, K, None, Part)));
         pragma
           Loop_Invariant (Final (Part, A (0) (0)) = Pending (Code, A, K));
         pragma
           Loop_Invariant
             (Eligible (Part, A (0) (0)) (J)
                = (I <= K and then Candidate (Code, A, I)));
         exit when K = Code'Length;
         Part :=
           Join (Part, Multiply (Leaf (K + 1, A, B), Code (K + 1).Repeat));
      end loop;
      pragma
        Assert
          (Same (Group (Code, A, B, 0), (Choose (None, Part), Code'Length)));
   end Flat_Effect;

   procedure Flat_Step
     (Code : Symbols; A : Frontier; C : Character; I : Natural)
   with
     Ghost => Static,
     Pre   => Fits (Code, A) and then Flat (Code) and then I <= Code'Length,
     Post  =>
       Mark (Move (Code, A, C), I)
       = (Candidate (Code, A, I)
          and then I > 0
          and then Pattern_Bytes.Contains (Code (I).Bytes, C))
   is
   begin
      Flat_Effect (Code, A, I);
      pragma
        Assert
          (Mark (Move (Code, A, C), I)
             = Delta_Word (Code, A, C, I / Width) (I mod Width));
   end Flat_Step;

   --  A gap with no incoming edge and no active position stays empty.
   procedure Gap
     (Code : Symbols; A : Frontier; C : Character; Lo, Hi : Natural)
   with
     Ghost => Static,
     Pre   =>
       Fits (Code, A)
       and then Flat (Code)
       and then Lo <= Hi
       and then Hi <= Code'Length
       and then (Lo = 0 or else not Pending (Code, A, Lo - 1))
       and then (for all I in Lo .. Hi => not Mark (A, I)),
     Post  =>
       not Pending (Code, A, Hi)
       and then (for all I in Lo .. Hi => not Mark (Move (Code, A, C), I))
   is
   begin
      for I in Lo .. Hi loop
         Flat_Step (Code, A, C, I);
         pragma Loop_Invariant (not Pending (Code, A, I));
         pragma
           Loop_Invariant
             (for all H in Lo .. I => not Mark (Move (Code, A, C), H));
      end loop;
   end Gap;

   --  Test a chain containing at most one variable-length atom. Once
   --  the fixed prefix and suffix are accounted for, the repeat length
   --  is uniquely determined, even for an overlapping leading glob '*'.
   function Fixed_Until (Code : Symbols; N : Natural) return Boolean
   is (for all I in 1 .. N => Code (I).Repeat = Once)
   with Ghost => Static, Pre => Code'First = 1 and N <= Code'Length;

   function Simple (Code : Symbols; K : Positive) return Boolean
   is (Flat (Code)
       and then K in Code'Range
       and then Fixed_Until (Code, K - 1)
       and then (for all I in Code'Range =>
                   (if I > K then Code (I).Repeat = Once)))
   with Ghost => Static, Pre => Code'First = 1;

   function Pivot (Code : Symbols) return Natural
   with Pre => Code'First = 1, Post => Pivot'Result <= Code'Length;
   pragma
     Postcondition
       (Static => (if Pivot'Result > 0 then Simple (Code, Pivot'Result)));

   function Pivot (Code : Symbols) return Natural is
      K : Natural := 0;
   begin
      for I in Code'Range loop
         if Code (I).Op /= Letter then
            return 0;
         elsif Code (I).Repeat /= Once then
            if K /= 0 then
               return 0;
            end if;
            K := I;
         end if;
         pragma Loop_Invariant (K <= I);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in 1 .. I =>
                   Code (J).Op = Letter
                   and (J = K or Code (J).Repeat = Once)));
      end loop;
      return (if K = 0 then Code'Length else K);
   end Pivot;

   function Equal_Prefix
     (Code : Symbols; Text : String; N : Natural) return Boolean
   is (for all I in 1 .. N =>
         Pattern_Bytes.Contains (Code (I).Bytes, Text (Text'First + (I - 1))))
   with Pre => Code'First = 1 and N <= Code'Length and N <= Text'Length;

   procedure Fixed_Step
     (Code : Symbols; Text : String; N : Natural; I : Positive)
   with
     Ghost => Static,
     Pre   =>
       Code'First = 1
       and then Flat (Code)
       and then N <= Text'Length
       and then I <= Code'Length
       and then Code (I).Repeat = Once,
     Post  =>
       Pending (Code, Reached (Code, Text, N), I)
       = (N > 0
          and then Pattern_Bytes.Contains
                     (Code (I).Bytes, Text (Text'First + (N - 1)))
          and then Pending (Code, Reached (Code, Text, N - 1), I - 1))
   is
   begin
      if N > 0 then
         Flat_Step
           (Code, Reached (Code, Text, N - 1), Text (Text'First + (N - 1)), I);
      end if;
   end Fixed_Step;

   procedure Single_Position (Code : Symbols; Text : String; N, I : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => I),
     Pre                =>
       Code'First = 1
       and then Flat (Code)
       and then N <= Text'Length
       and then I <= Code'Length
       and then Fixed_Until (Code, I),
     Post               =>
       Pending (Code, Reached (Code, Text, N), I)
       = (N = I and then Equal_Prefix (Code, Text, N))
   is
   begin
      if I > 0 then
         Fixed_Step (Code, Text, N, I);
         if N > 0 then
            Single_Position (Code, Text, N - 1, I - 1);
            if N = I then
               pragma
                 Assert
                   (Equal_Prefix (Code, Text, N)
                      = (Equal_Prefix (Code, Text, N - 1)
                         and Pattern_Bytes.Contains
                               (Code (I).Bytes, Text (Text'First + (N - 1)))));
            end if;
         end if;
      elsif N > 0 then
         Flat_Step
           (Code, Reached (Code, Text, N - 1), Text (Text'First + (N - 1)), 0);
      end if;
   end Single_Position;

   function Through_Pivot
     (Code : Symbols; Text : String; N : Natural; K : Positive) return Boolean
   is (N >= K - 1
       and then (case Code (K).Repeat is
                   when Once  => N = K,
                   when Plus  => N >= K,
                   when Star  => True,
                   when Maybe => N <= K)
       and then Equal_Prefix (Code, Text, K - 1)
       and then (for all I in K .. N =>
                   Pattern_Bytes.Contains
                     (Code (K).Bytes, Text (Text'First + (I - 1)))))
   with
     Pre => K in Code'Range and then Code'First = 1 and then N <= Text'Length;

   procedure Lemma_Pivot
     (Code : Symbols; Text : String; N : Natural; K : Positive)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Pre                =>
       Code'First = 1 and then Simple (Code, K) and then N <= Text'Length,
     Post               =>
       Pending (Code, Reached (Code, Text, N), K)
       = Through_Pivot (Code, Text, N, K)
   is
   begin
      Single_Position (Code, Text, N, K - 1);
      if N > 0 then
         declare
            Prev : constant Frontier := Reached (Code, Text, N - 1);
            C    : constant Character := Text (Text'First + (N - 1));
         begin
            Single_Position (Code, Text, N - 1, K - 1);
            Lemma_Pivot (Code, Text, N - 1, K);
            Flat_Step (Code, Prev, C, K);
            pragma
              Assert
                (Candidate (Code, Prev, K)
                   = (Pending (Code, Prev, K - 1)
                      or else (Code (K).Repeat in Plus | Star
                               and then Pending (Code, Prev, K))));
            if N > K and then Code (K).Repeat in Plus | Star then
               pragma
                 Assert
                   (Through_Pivot (Code, Text, N, K)
                      = (Through_Pivot (Code, Text, N - 1, K)
                         and Pattern_Bytes.Contains (Code (K).Bytes, C)));
            end if;
         end;
      end if;
   end Lemma_Pivot;

   function Direct_Check
     (Code : Symbols; Text : String; K : Positive) return Boolean
   with
     Pre  => (Static => Code'First = 1 and then Simple (Code, K)),
     Post => (Static => Direct_Check'Result = Language (Code, Text))
   is
      N : Natural := Text'Length;
   begin
      Flat_Effect (Code, Reached (Code, Text, N), 0);
      for I in reverse K .. Code'Length loop
         pragma Loop_Invariant (N <= Text'Length);
         pragma
           Loop_Invariant
             (Static =>
                Language (Code, Text)
                = Pending (Code, Reached (Code, Text, N), I));
         exit when I = K;
         Fixed_Step (Code, Text, N, I);
         if N = 0
           or else not Pattern_Bytes.Contains
                         (Code (I).Bytes, Text (Text'First + (N - 1)))
         then
            return False;
         end if;
         N := N - 1;
      end loop;
      Lemma_Pivot (Code, Text, N, K);
      return Through_Pivot (Code, Text, N, K);
   end Direct_Check;

   type Marks is array (Natural range <>) of Boolean with Pack;

   function Represents (S : Marks; A : Frontier) return Boolean
   is (S'First = 0
       and then A'First = 0
       and then S'Last / Width = A'Last
       and then (for all I in S'Range => S (I) = Mark (A, I)))
   with Ghost => Static;

   function Enclosed (S : Marks; Lo, Hi : Natural) return Boolean
   is (Lo <= Hi
       and then Hi <= S'Last
       and then (for all I in S'Range => (if S (I) then I in Lo .. Hi)))
   with Ghost => Static;

   --  Update a flat position set in place. A step needs only the current
   --  mark and the carry from the preceding letter. Bound the scan by
   --  the previous live interval and its possible optional continuation.
   procedure Advance
     (Code   : Symbols;
      Text   : String;
      N      : Positive;
      S      : in out Marks;
      Lo, Hi : in out Natural)
   with
     Pre  =>
       Code'First = 1
       and then Code'Length > 0
       and then N <= Text'Length
       and then S'First = 0
       and then S'Last = Code'Length
       and then Lo <= Hi
       and then Hi <= S'Last,
     Post => Lo <= Hi and then Hi <= S'Last;
   pragma
     Precondition
       (Static =>
          Flat (Code)
          and then Enclosed (S, Lo, Hi)
          and then Represents (S, Reached (Code, Text, N - 1)));
   pragma
     Postcondition
       (Static =>
          Enclosed (S, Lo, Hi)
          and then Represents (S, Reached (Code, Text, N)));

   procedure Advance
     (Code   : Symbols;
      Text   : String;
      N      : Positive;
      S      : in out Marks;
      Lo, Hi : in out Natural)
   is
      C     : constant Character := Text (Text'First + (N - 1));
      First : constant Positive := Positive'Max (1, Lo);
      Last  : constant Natural := Hi;
      Carry : Boolean := S (0);
      A     : constant Frontier := Reached (Code, Text, N - 1)
      with Ghost => Static;
      Next  : constant Frontier := Reached (Code, Text, N)
      with Ghost => Static;
   begin
      Lemma_Step (Code, Text, N, A);
      if First > 1 then
         Gap (Code, A, C, 0, First - 1);
      else
         Flat_Step (Code, A, C, 0);
      end if;
      pragma
        Assert
          (Static =>
             (for all H in Code'Range => (if H > Last then not Mark (A, H))));
      S (0) := False;
      Lo := 0;
      Hi := 0;
      for I in First .. Code'Length loop
         pragma Loop_Invariant (Lo <= Hi and then Hi < I);
         pragma Loop_Invariant (Static => Carry = Pending (Code, A, I - 1));
         pragma
           Loop_Invariant
             (Static => (for all H in 0 .. I - 1 => S (H) = Mark (Next, H)));
         pragma
           Loop_Invariant
             (Static =>
                (for all H in 0 .. I - 1 => (if S (H) then H in Lo .. Hi)));
         pragma
           Loop_Invariant
             (Static =>
                (for all H in I .. Code'Length => S (H) = Mark (A, H)));

         if I > Last and then not Carry then
            Gap (Code, A, C, I, Code'Length);
            pragma
              Assert
                (Static =>
                   (for all H in I .. Code'Length => S (H) = Mark (Next, H)));
            pragma Assert (Static => Represents (S, Next));
            return;
         end if;
         Flat_Step (Code, A, C, I);
         declare
            Old : constant Boolean := S (I);
            Q   : constant Multiplier := Code (I).Repeat;
         begin
            S (I) :=
              (Carry or else (Old and Q in Star | Plus))
              and then Pattern_Bytes.Contains (Code (I).Bytes, C);
            Carry := Old or else (Carry and Q in Star | Maybe);
         end;
         if S (I) then
            if Hi = 0 then
               Lo := I;
            end if;
            Hi := I;
         end if;
      end loop;
      pragma Assert (Static => Represents (S, Next));
   end Advance;

   function Flat_Check (Code : Symbols; Text : String) return Boolean
   with
     Pre  => (Static => Code'First = 1 and then Flat (Code)),
     Post => (Static => Flat_Check'Result = Language (Code, Text))
   is
      S      : Marks (0 .. Code'Length) := [0 => True, others => False];
      Lo, Hi : Natural := 0;
      A      : constant Frontier := Reached (Code, Text, Text'Length)
      with Ghost => Static;
   begin
      for N in 1 .. Text'Length loop
         pragma Loop_Invariant (Static => Enclosed (S, Lo, Hi));
         pragma
           Loop_Invariant
             (Static => Represents (S, Reached (Code, Text, N - 1)));
         Advance (Code, Text, N, S, Lo, Hi);
      end loop;
      pragma Assert (Static => Represents (S, A));
      Flat_Effect (Code, A, 0);
      for I in reverse Code'Range loop
         pragma
           Loop_Invariant
             (Static => Pending (Code, A, Code'Length) = Pending (Code, A, I));
         if S (I) then
            return True;
         elsif Code (I).Repeat not in Star | Maybe then
            return False;
         end if;
      end loop;
      return S (0);
   end Flat_Check;

   function Simulate (Code : Symbols; Text : String) return Boolean is
      K : constant Natural := Pivot (Code);
   begin
      if Code'Length = 0 then
         return True;
      elsif K > 0 then
         return Direct_Check (Code, Text, K);
      elsif Flat (Code) then
         return Flat_Check (Code, Text);
      end if;
      declare
         A : Frontier := Start (Code);
      begin
         for I in 1 .. Text'Length loop
            pragma Loop_Invariant (Fits (Code, A));
            pragma
              Loop_Invariant (Static => Same (A, Reached (Code, Text, I - 1)));
            Lemma_Step (Code, Text, I, A);
            A := Move (Code, A, Text (Text'First + (I - 1)));
         end loop;
         pragma Assert (Static => Same (A, Reached (Code, Text, Text'Length)));
         return Accepting (Code, A);
      end;
   end Simulate;
end Regexp_Positions;
