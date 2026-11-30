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
end BWT_Induced.Cycles;
