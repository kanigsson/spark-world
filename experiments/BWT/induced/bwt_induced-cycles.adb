with BWT.Rotations;

package body BWT_Induced.Cycles
  with SPARK_Mode
is
   procedure Order_Laws (Text : Symbols; A, B : BWT.Rotation; Size : Natural)
   is
   begin
      if Size > 0 then
         Order_Laws (Text, A, B, Size - 1);
      end if;
   end Order_Laws;

   procedure Prefix_Order
     (Text : Symbols; A, B : BWT.Rotation; Short, Long : Natural) is
   begin
      if Short < Long then
         Prefix_Order (Text, A, B, Short, Long - 1);
      end if;
   end Prefix_Order;

   procedure Transitive
     (Text : Symbols; A, B, C : BWT.Rotation; Size : Natural) is
   begin
      if Size > 0 then
         Transitive (Text, A, B, C, Size - 1);
      end if;
   end Transitive;

   procedure Key_Transitive (Text : Symbols; A, B, C : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      Transitive (Text, A, B, C, 2 * Text'Length);
   end Key_Transitive;

   procedure Key_Total (Text : Symbols; A, B : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      Order_Laws (Text, A, B, 2 * Text'Length);
   end Key_Total;
   procedure Modulo_Period (X : Natural; P : Positive)
   with
     Pre  => X <= 5 * BWT.Max_Length and then P <= X,
     Post => X mod P = (X - P) mod P;

   procedure Modulo_Period (X : Natural; P : Positive) is
   begin
      pragma Assert (X / P = (X - P) / P + 1);
   end Modulo_Period;

   procedure Letter_Zero (Text : Symbols; R : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      null;
   end Letter_Zero;

   procedure Letter_Next (Text : Symbols; R : BWT.Rotation; K : Natural) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      if R.Offset + 1 = R.Length then
         Modulo_Period (R.Offset + K + 1, R.Length);
      end if;
   end Letter_Next;

   procedure Order_Next (Text : Symbols; A, B : BWT.Rotation; K : Natural) is
      NA : constant BWT.Rotation := Next_Rotation (A);
      NB : constant BWT.Rotation := Next_Rotation (B);
   begin
      for J in 0 .. K loop
         pragma
           Loop_Invariant
             (Equal_Prefix (Text, A, B, J + 1)
                = (Letter (Text, A, 0) = Letter (Text, B, 0)
                   and then Equal_Prefix (Text, NA, NB, J))
                and then LE (Text, A, B, J + 1)
                         = (Letter (Text, A, 0) < Letter (Text, B, 0)
                            or else (Letter (Text, A, 0) = Letter (Text, B, 0)
                                     and then LE (Text, NA, NB, J))));
         if J < K then
            Letter_Next (Text, A, J);
            Letter_Next (Text, B, J);
         end if;
      end loop;
   end Order_Next;

   procedure Period (Text : Symbols; A : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then K in A.Length .. 4 * BWT.Max_Length,
     Post => Letter (Text, A, K) = Letter (Text, A, K - A.Length);

   procedure Period (Text : Symbols; A : BWT.Rotation; K : Natural) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      Modulo_Period (A.Offset + K, A.Length);
   end Period;

   procedure Prefix_Letter
     (Text : Symbols; A, B : BWT.Rotation; Size, K : Natural)
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length
       and then K < Size
       and then Equal_Prefix (Text, A, B, Size),
     Post               => Letter (Text, A, K) = Letter (Text, B, K),
     Subprogram_Variant => (Decreases => Size);

   procedure Prefix_Letter
     (Text : Symbols; A, B : BWT.Rotation; Size, K : Natural) is
   begin
      if K + 1 < Size then
         Prefix_Letter (Text, A, B, Size - 1, K);
      end if;
   end Prefix_Letter;

   procedure Same_Length_Extend
     (Text : Symbols; A, B : BWT.Rotation; H, Size : Natural) is
   begin
      if Size <= H then
         Order_Laws (Text, A, B, H);
         Prefix_Order (Text, A, B, Size, H);
      else
         for K in H .. Size - 1 loop
            pragma Loop_Invariant (Equal_Prefix (Text, A, B, K));
            Period (Text, A, K);
            Period (Text, B, K);
            Prefix_Letter (Text, A, B, K, K - A.Length);
         end loop;
      end if;
   end Same_Length_Extend;

   procedure Adjacent_Order (Text : Symbols; A : BWT.Rotation) is
      B : constant BWT.Rotation := Next_Rotation (A);
      C : constant BWT.Rotation := Next_Rotation (B);
      H : constant Natural := 2 * Text'Length;
   begin
      Order_Next (Text, A, B, H - 1);
      if Equal_Prefix (Text, B, C, H - 1) then
         Same_Length_Extend (Text, B, C, H - 1, H);
      end if;
   end Adjacent_Order;
   procedure Count_Successor (Text : Symbols; Bound, Size : Natural) is
   begin
      if Size > 0 then
         Count_Successor (Text, Bound, Size - 1);
      end if;
   end Count_Successor;

   procedure Count_Alphabet
     (Text : Symbols; Alphabet : Positive; Size : Natural) is
   begin
      if Size > 0 then
         Count_Alphabet (Text, Alphabet, Size - 1);
      end if;
   end Count_Alphabet;
   procedure Count_Prefix (Text : Symbols; Value, Short, Long : Natural) is
   begin
      if Short < Long then
         Count_Prefix (Text, Value, Short, Long - 1);
      end if;
   end Count_Prefix;

   procedure Count_Bounds (Text : Symbols; Lo, Hi, Size : Natural) is
   begin
      if Size > 0 then
         Count_Bounds (Text, Lo, Hi, Size - 1);
      end if;
   end Count_Bounds;

   procedure Marked_Prefix
     (Text : Symbols; Marks : Numbers; Value, Short, Long : Natural) is
   begin
      if Short < Long then
         Marked_Prefix (Text, Marks, Value, Short, Long - 1);
      end if;
   end Marked_Prefix;

   function Seed_Slot
     (Text : Symbols; Marks : Numbers; P : Positive) return Positive
   is
      C : constant Natural := Symbol'Pos (Text (P));
   begin
      Count_Prefix (Text, C, P, Text'Length);
      Count_Successor (Text, C, Text'Length);
      return
        1
        + Count_Less (Text, C + 1, Text'Length)
        - Count_Marked (Text, Marks, C, P);
   end Seed_Slot;

   procedure Seed_Distinct (Text : Symbols; Marks : Numbers; P, Q : Positive)
   is
      CP : constant Natural := Symbol'Pos (Text (P));
      CQ : constant Natural := Symbol'Pos (Text (Q));
      SP : constant Positive := Seed_Slot (Text, Marks, P);
      SQ : constant Positive := Seed_Slot (Text, Marks, Q);
   begin
      if P > Q then
         Seed_Distinct (Text, Marks, Q, P);
      elsif CP = CQ then
         Marked_Prefix (Text, Marks, CP, P, Q - 1);
         pragma
           Assert
             (Count_Marked (Text, Marks, CP, P)
                < Count_Marked (Text, Marks, CQ, Q));
      elsif CP < CQ then
         Count_Bounds (Text, CP + 1, CQ, Text'Length);
         pragma Assert (SP < SQ);
      else
         Count_Bounds (Text, CQ + 1, CP, Text'Length);
         pragma Assert (SQ < SP);
      end if;
   end Seed_Distinct;
   procedure Seed_Distinct_Prefix
     (Text : Symbols; Marks : Numbers; P : Positive) is
   begin
      for Q in 1 .. P - 1 loop
         if Marks (Q) > 0 then
            Seed_Distinct (Text, Marks, P, Q);
         end if;
         pragma
           Loop_Invariant
             (for all R in 1 .. Q =>
                (if Marks (R) > 0
                 then
                   Seed_Slot (Text, Marks, P) /= Seed_Slot (Text, Marks, R)));
      end loop;
   end Seed_Distinct_Prefix;
   procedure Decide (Text : Symbols; A, B : BWT.Rotation; K, Size : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length
       and then K < Size
       and then Equal_Prefix (Text, A, B, K)
       and then Letter (Text, A, K) /= Letter (Text, B, K),
     Post =>
       LE (Text, A, B, Size) = (Letter (Text, A, K) < Letter (Text, B, K))
       and then not Equal_Prefix (Text, A, B, Size);

   procedure Decide (Text : Symbols; A, B : BWT.Rotation; K, Size : Natural) is
   begin
      for N in K + 1 .. Size loop
         pragma Loop_Invariant (not Equal_Prefix (Text, A, B, N));
         pragma
           Loop_Invariant
             (LE (Text, A, B, N)
                = (Letter (Text, A, K) < Letter (Text, B, K)));
      end loop;
   end Decide;

   function Leading_Run (Text : Symbols; R : BWT.Rotation) return Positive
   with
     Pre  => Supported (Text) and then BWT.Valid (R, Text'Length),
     Post =>
       Leading_Run'Result <= R.Length
       and then (for all K in 0 .. Leading_Run'Result - 1 =>
                   Letter (Text, R, K) = Letter (Text, R, 0))
       and then (if Leading_Run'Result < R.Length
                 then
                   Letter (Text, R, Leading_Run'Result)
                   /= Letter (Text, R, 0));

   function Leading_Run (Text : Symbols; R : BWT.Rotation) return Positive is
   begin
      for K in 1 .. R.Length - 1 loop
         if Letter (Text, R, K) /= Letter (Text, R, 0) then
            return K;
         end if;
         pragma
           Loop_Invariant
             (for all J in 0 .. K =>
                Letter (Text, R, J) = Letter (Text, R, 0));
      end loop;
      return R.Length;
   end Leading_Run;

   procedure Run_Type (Text : Symbols; R : BWT.Rotation; K : Positive)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= R.Length
       and then (for all J in 0 .. K - 1 =>
                   Letter (Text, R, J) = Letter (Text, R, 0))
       and then (if K < R.Length
                 then Letter (Text, R, K) /= Letter (Text, R, 0)),
     Post =>
       LE (Text, R, Next_Rotation (R), 2 * Text'Length)
       = (K = R.Length or else Letter (Text, R, 0) < Letter (Text, R, K))
       and then (if K = R.Length
                 then
                   Equal_Prefix (Text, R, Next_Rotation (R), 2 * Text'Length));

   procedure Run_Type (Text : Symbols; R : BWT.Rotation; K : Positive) is
      Next : constant BWT.Rotation := Next_Rotation (R);
   begin
      for J in 1 .. K - 1 loop
         Letter_Next (Text, R, J - 1);
         pragma Loop_Invariant (Equal_Prefix (Text, R, Next, J));
      end loop;
      Letter_Next (Text, R, K - 1);
      if K < R.Length then
         Decide (Text, R, Next, K - 1, 2 * Text'Length);
      else
         Period (Text, R, K);
         pragma Assert (Equal_Prefix (Text, R, Next, K));
         Same_Length_Extend (Text, R, Next, K, 2 * Text'Length);
         Order_Laws (Text, R, Next, 2 * Text'Length);
      end if;
   end Run_Type;

   procedure Constant_Letter (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= 4 * BWT.Max_Length
       and then (for all J in 0 .. R.Length - 1 =>
                   Letter (Text, R, J) = Letter (Text, R, 0)),
     Post               => Letter (Text, R, K) = Letter (Text, R, 0),
     Subprogram_Variant => (Decreases => K);

   procedure Constant_Letter (Text : Symbols; R : BWT.Rotation; K : Natural) is
   begin
      if K >= R.Length then
         Period (Text, R, K);
         Constant_Letter (Text, R, K - R.Length);
      end if;
   end Constant_Letter;

   procedure Type_Separation (Text : Symbols; A, B : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
      KA : constant Positive := Leading_Run (Text, A);
      KB : constant Positive := Leading_Run (Text, B);
      K  : constant Positive :=
        (if KB = B.Length then KA else Positive'Min (KA, KB));
   begin
      Run_Type (Text, A, KA);
      Run_Type (Text, B, KB);
      for J in 1 .. K loop
         if KB = B.Length then
            Constant_Letter (Text, B, J - 1);
         end if;
         pragma Loop_Invariant (Equal_Prefix (Text, A, B, J));
      end loop;
      if KB = B.Length then
         Constant_Letter (Text, B, K);
      end if;
      pragma Assert (Letter (Text, A, K) < Letter (Text, B, K));
      Decide (Text, A, B, K, 2 * Text'Length);
      Order_Laws (Text, A, B, 2 * Text'Length);
   end Type_Separation;
   procedure Singleton_Before_S (Text : Symbols; A, B : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
      K : constant Positive := Leading_Run (Text, B);
   begin
      Order_Laws (Text, B, Next_Rotation (B), 2 * Text'Length);
      Run_Type (Text, B, K);
      pragma Assert (K < B.Length);
      for J in 1 .. K loop
         Constant_Letter (Text, A, J - 1);
         pragma Loop_Invariant (Equal_Prefix (Text, A, B, J));
      end loop;
      Constant_Letter (Text, A, K);
      Decide (Text, A, B, K, 2 * Text'Length);
      Order_Laws (Text, A, B, 2 * Text'Length);
   end Singleton_Before_S;
   function Projection (Text : Symbols; Pivot : Symbol) return String
   with
     Pre  => Supported (Text),
     Post =>
       BWT.Supported (Projection'Result)
       and then Projection'Result'Length = Text'Length
       and then (for all I in Text'Range =>
                   Projection'Result (I)
                   = (if Text (I) = Pivot then 'a' else 'b'));

   function Projection (Text : Symbols; Pivot : Symbol) return String is
      Result : String (1 .. Text'Length)
      with Relaxed_Initialization;
   begin
      for I in Result'Range loop
         Result (I) := (if Text (I) = Pivot then 'a' else 'b');
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Result (J)'Initialized
                and then Result (J) = (if Text (J) = Pivot then 'a' else 'b'));
      end loop;
      pragma Assert (Result'Initialized);
      return Result;
   end Projection;

   function Projects
     (Text : Symbols; S : String; Pivot : Symbol) return Boolean
   is (Supported (Text)
       and then BWT.Supported (S)
       and then S'Length = Text'Length
       and then (for all I in Text'Range =>
                   S (I) = (if Text (I) = Pivot then 'a' else 'b')));

   procedure Projection_Letter
     (Text  : Symbols;
      S     : String;
      Pivot : Symbol;
      R     : BWT.Rotation;
      K     : Natural)
   with
     Pre  =>
       Projects (Text, S, Pivot)
       and then BWT.Valid (R, Text'Length)
       and then K <= 4 * BWT.Max_Length,
     Post =>
       BWT.Letter (S, R, K)
       = (if Letter (Text, R, K) = Pivot then 'a' else 'b');

   procedure Projection_Letter
     (Text  : Symbols;
      S     : String;
      Pivot : Symbol;
      R     : BWT.Rotation;
      K     : Natural)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", BWT.Letter);
   begin
      null;
   end Projection_Letter;

   procedure Projection_Prefix
     (Text  : Symbols;
      S     : String;
      Pivot : Symbol;
      A, B  : BWT.Rotation;
      Size  : Natural)
   with
     Pre  =>
       Projects (Text, S, Pivot)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length
       and then Equal_Prefix (Text, A, B, Size),
     Post => BWT.Equal_Prefix (S, A, B, Size);

   procedure Projection_Prefix
     (Text  : Symbols;
      S     : String;
      Pivot : Symbol;
      A, B  : BWT.Rotation;
      Size  : Natural) is
   begin
      for J in 1 .. Size loop
         Prefix_Letter (Text, A, B, Size, J - 1);
         Projection_Letter (Text, S, Pivot, A, J - 1);
         Projection_Letter (Text, S, Pivot, B, J - 1);
         pragma Loop_Invariant (BWT.Equal_Prefix (S, A, B, J));
      end loop;
   end Projection_Prefix;

   procedure Extended_Letter
     (Text : Symbols; A, B : BWT.Rotation; Size, K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size in A.Length + B.Length .. 4 * BWT.Max_Length
       and then K < Size
       and then Equal_Prefix (Text, A, B, A.Length + B.Length),
     Post => Letter (Text, A, K) = Letter (Text, B, K);

   procedure Extended_Letter
     (Text : Symbols; A, B : BWT.Rotation; Size, K : Natural)
   is
      Pivot : constant Symbol := Letter (Text, A, K);
      S     : constant String := Projection (Text, Pivot);
   begin
      Projection_Prefix (Text, S, Pivot, A, B, A.Length + B.Length);
      BWT.Rotations.Extend_Equality (S, A, B, Size);
      BWT.Rotations.Prefix_Letter (S, A, B, Size, K);
      Projection_Letter (Text, S, Pivot, A, K);
      Projection_Letter (Text, S, Pivot, B, K);
   end Extended_Letter;

   procedure Extend_Equality
     (Text : Symbols; A, B : BWT.Rotation; Size : Natural) is
   begin
      for K in A.Length + B.Length .. Size - 1 loop
         --  This branch is impossible. The projection selects the symbol at
         --  the alleged mismatch; it does not need to preserve arbitrary order.
         if Letter (Text, A, K) /= Letter (Text, B, K) then
            Extended_Letter (Text, A, B, Size, K);
            pragma Assert (False);
         end if;
         pragma Loop_Invariant (Equal_Prefix (Text, A, B, K + 1));
      end loop;
   end Extend_Equality;
   procedure Equal_Horizon (Text : Symbols; A, B : BWT.Rotation) is
      H : constant Natural := 2 * Text'Length;
   begin
      if A.Length + B.Length <= H - 1 then
         Order_Laws (Text, A, B, H - 1);
         Prefix_Order (Text, A, B, A.Length + B.Length, H - 1);
         Extend_Equality (Text, A, B, H);
      else
         Same_Length_Extend (Text, A, B, H - 1, H);
      end if;
   end Equal_Horizon;

   procedure Shift_Letter (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= 4 * BWT.Max_Length,
     Post =>
       Letter (Text, BWT.Previous (R), K)
       = Letter (Text, R, (if K = 0 then R.Length - 1 else K - 1));

   procedure Shift_Letter (Text : Symbols; R : BWT.Rotation; K : Natural) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      if R.Offset = 0 and then K > 0 then
         Modulo_Period (R.Length - 1 + K, R.Length);
      elsif R.Offset > 0 and then K = 0 then
         Modulo_Period (R.Offset + R.Length - 1, R.Length);
      end if;
   end Shift_Letter;

   procedure Prepend_Order (Text : Symbols; A, B : BWT.Rotation) is
      PA : constant BWT.Rotation := BWT.Previous (A);
      PB : constant BWT.Rotation := BWT.Previous (B);
   begin
      Shift_Letter (Text, A, 0);
      Shift_Letter (Text, B, 0);
      for K in 1 .. 2 * Text'Length loop
         Shift_Letter (Text, A, K - 1);
         Shift_Letter (Text, B, K - 1);
         pragma
           Loop_Invariant
             (Equal_Prefix (Text, PA, PB, K)
                = (Letter (Text, A, A.Length - 1)
                   = Letter (Text, B, B.Length - 1)
                   and then Equal_Prefix (Text, A, B, K - 1)));
         pragma Loop_Invariant (LE (Text, PA, PB, K));
      end loop;
   end Prepend_Order;

   procedure Unprepend (Text : Symbols; A, B : BWT.Rotation) is
      PA : constant BWT.Rotation := BWT.Previous (A);
      PB : constant BWT.Rotation := BWT.Previous (B);
      H  : constant Natural := 2 * Text'Length;
   begin
      Shift_Letter (Text, A, 0);
      Shift_Letter (Text, B, 0);
      for K in 0 .. H - 1 loop
         pragma
           Loop_Invariant
             (LE (Text, PA, PB, K + 1) = LE (Text, A, B, K)
                and then Equal_Prefix (Text, PA, PB, K + 1)
                         = Equal_Prefix (Text, A, B, K));
         if K + 1 < H then
            Shift_Letter (Text, A, K + 1);
            Shift_Letter (Text, B, K + 1);
         end if;
      end loop;
      if Equal_Prefix (Text, A, B, H - 1) then
         Equal_Horizon (Text, A, B);
         Order_Laws (Text, A, B, H);
      end if;
   end Unprepend;

   procedure Preceding_Equal (Text : Symbols; A, B : BWT.Rotation) is
      K : constant Natural := A.Length + B.Length - 1;
   begin
      Prefix_Letter (Text, A, B, 2 * Text'Length, K);
      Prefix_Letter (Text, A, B, 2 * Text'Length, A.Length - 1);
      Prefix_Letter (Text, A, B, 2 * Text'Length, B.Length - 1);
      Period (Text, A, K);
      Period (Text, B, K);
   end Preceding_Equal;

   procedure Shift_Equal (Text : Symbols; A, B : BWT.Rotation) is
   begin
      Preceding_Equal (Text, A, B);
      Order_Laws (Text, A, B, 2 * Text'Length);
      Prepend_Order (Text, A, B);
      Prepend_Order (Text, B, A);
      Order_Laws (Text, BWT.Previous (A), BWT.Previous (B), 2 * Text'Length);
   end Shift_Equal;
   procedure Base_Minimal
     (Text : Symbols; Rows : BWT.Table; P : Positive; R : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then BWT.Valid (R, Text'Length)
       and then R.First = Rows (P).First
       and then R.Length = Rows (P).Length,
     Post => LE (Text, (R.First, R.Length, 0), R, 2 * Text'Length);

   procedure Base_Minimal
     (Text : Symbols; Rows : BWT.Table; P : Positive; R : BWT.Rotation)
   is
      use type BWT.Rotation;
   begin
      pragma Assert (Rows (R.First + R.Offset) = R);
      Order_Laws (Text, (R.First, R.Length, 0), R, 2 * Text'Length);
   end Base_Minimal;

   procedure Equal_Start (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then Q in Rows'Range
       and then Rows (P).Offset = 0
       and then Equal_Prefix (Text, Rows (P), Rows (Q), 2 * Text'Length),
     Post => Rows (Q).Offset = 0;

   procedure Equal_Start (Text : Symbols; Rows : BWT.Table; P, Q : Positive) is
      use type BWT.Rotation;
      A : BWT.Rotation := Rows (P);
      B : BWT.Rotation := Rows (Q);
   begin
      if Rows (Q).Offset = 0 then
         return;
      end if;
      for D in 1 .. Rows (Q).Offset loop
         Shift_Equal (Text, A, B);
         A := BWT.Previous (A);
         B := BWT.Previous (B);
         pragma
           Loop_Invariant
             (BWT.Valid (A, Text'Length) and then BWT.Valid (B, Text'Length));
         pragma
           Loop_Invariant
             (A.First = Rows (P).First and then A.Length = Rows (P).Length);
         pragma
           Loop_Invariant
             (B = (Rows (Q).First, Rows (Q).Length, Rows (Q).Offset - D));
         pragma Loop_Invariant (Equal_Prefix (Text, A, B, 2 * Text'Length));
      end loop;
      Base_Minimal (Text, Rows, P, A);
      Order_Laws (Text, A, B, 2 * Text'Length);
      Order_Laws (Text, Rows (P), Rows (Q), 2 * Text'Length);
      Transitive (Text, Rows (Q), Rows (P), A, 2 * Text'Length);
      Transitive (Text, Rows (Q), A, B, 2 * Text'Length);
      pragma Assert (False);
   end Equal_Start;

   procedure Equal_Wraps (Text : Symbols; Rows : BWT.Table; P, Q : Positive) is
   begin
      if Rows (P).Offset = 0 then
         Equal_Start (Text, Rows, P, Q);
      elsif Rows (Q).Offset = 0 then
         Order_Laws (Text, Rows (P), Rows (Q), 2 * Text'Length);
         Equal_Start (Text, Rows, Q, P);
      end if;
   end Equal_Wraps;

   procedure Previous_Tie (Rows : BWT.Table; P, Q : Positive)
   with
     Pre  =>
       Factors.Layout (Rows, Rows'Length)
       and then P in Rows'Range
       and then Q in Rows'Range
       and then P >= Q
       and then (Rows (P).Offset = 0) = (Rows (Q).Offset = 0),
     Post =>
       BWT.Tie_LE
         (BWT.Previous (Rows (P)), BWT.Previous (Rows (Q)), BWT.Later_First);

   procedure Previous_Tie (Rows : BWT.Table; P, Q : Positive) is
   begin
      if Rows (P).Offset = 0 and then P > Q then
         pragma Assert (Rows (P).First = P and then Rows (Q).First = Q);
         if P <= Q + Rows (Q).Length - 1 then
            pragma Assert (Rows (P).First = Q);
            pragma Assert (False);
         end if;
         pragma Assert (P > Q + Rows (Q).Length - 1);
      end if;
   end Previous_Tie;

   procedure Induce_Order (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
      A  : constant BWT.Rotation := Rows (P);
      B  : constant BWT.Rotation := Rows (Q);
      PA : constant BWT.Rotation := BWT.Previous (A);
      PB : constant BWT.Rotation := BWT.Previous (B);
   begin
      Prepend_Order (Text, A, B);
      if Letter (Text, A, A.Length - 1) < Letter (Text, B, B.Length - 1) then
         Shift_Letter (Text, A, 0);
         Shift_Letter (Text, B, 0);
         Decide (Text, PA, PB, 0, 2 * Text'Length);
      elsif Equal_Prefix (Text, PA, PB, 2 * Text'Length) then
         Order_Laws (Text, PA, PB, 2 * Text'Length);
         Unprepend (Text, B, A);
         Order_Laws (Text, A, B, 2 * Text'Length);
         Equal_Wraps (Text, Rows, P, Q);
         Previous_Tie (Rows, P, Q);
      end if;
   end Induce_Order;
   procedure Factor_Chain (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   is
      use type BWT.Rotation;
   begin
      Order_Laws (Text, Rows (P), Rows (P), 2 * Text'Length);
      for I in P + 1 .. Q loop
         if Rows (I).Offset = 0 then
            Transitive
              (Text,
               Rows (I),
               (Rows (I - 1).First, Rows (I - 1).Length, 0),
               Rows (P),
               2 * Text'Length);
         else
            pragma Assert (Rows (I - 1).First = Rows (I).First);
            pragma Assert (Rows (I - 1).Length = Rows (I).Length);
         end if;
         pragma
           Loop_Invariant
             (LE
                (Text,
                 (Rows (I).First, Rows (I).Length, 0),
                 Rows (P),
                 2 * Text'Length));
      end loop;
   end Factor_Chain;

   procedure Singleton_Order
     (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      Factor_Chain (Text, Rows, P, Q);
      Prefix_Order (Text, Rows (Q), Rows (P), 1, 2 * Text'Length);
      Letter_Zero (Text, Rows (P));
      Letter_Zero (Text, Rows (Q));
   end Singleton_Order;

   procedure Strict_Type (Text : Symbols; Rows : BWT.Table; P : Positive) is
      use type BWT.Rotation;
      A : BWT.Rotation := Rows (P);
      B : BWT.Rotation := Next_Rotation (A);
      F : constant Positive := Rows (P).First;
   begin
      if Equal_Prefix (Text, A, B, 2 * Text'Length) then
         for D in 1 .. Rows (P).Offset loop
            Shift_Equal (Text, A, B);
            A := BWT.Previous (A);
            B := BWT.Previous (B);
            pragma
              Loop_Invariant
                (BWT.Valid (A, Text'Length)
                   and then BWT.Valid (B, Text'Length));
            pragma
              Loop_Invariant (A = (F, Rows (P).Length, Rows (P).Offset - D));
            pragma Loop_Invariant (B = Next_Rotation (A));
            pragma Loop_Invariant (Equal_Prefix (Text, A, B, 2 * Text'Length));
         end loop;
         pragma Assert (A = Rows (F));
         pragma Assert (B = Rows (F + 1));
         Equal_Start (Text, Rows, F, F + 1);
         pragma Assert (False);
      end if;
   end Strict_Type;
end BWT_Induced.Cycles;
