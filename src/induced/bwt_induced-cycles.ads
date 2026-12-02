with BWT_Induced.Factors;

--  The same circular-word specification serves the byte alphabet and the
--  integer names in recursive reductions. Boundaries describe complete Lyndon
--  cycles in nonincreasing order; a shape alone does not imply this property.

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
package BWT_Induced.Cycles with SPARK_Mode, Ghost is
   function Supported (Text : Symbols) return Boolean
   is (Text'First = 1 and then Text'Length <= BWT.Max_Length);

   function Letter
     (Text : Symbols; R : BWT.Rotation; K : Natural) return Symbol
   is (Text (R.First + (R.Offset + K) mod R.Length))
   with
     Pre      =>
       Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= 4 * BWT.Max_Length,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Equal_Prefix
     (Text : Symbols; A, B : BWT.Rotation; Size : Natural) return Boolean
   is (if Size = 0
       then True
       else
         Equal_Prefix (Text, A, B, Size - 1)
         and then Letter (Text, A, Size - 1) = Letter (Text, B, Size - 1))
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length,
     Post               =>
       Equal_Prefix'Result
       = (for all K in 1 .. Size =>
            Letter (Text, A, K - 1) = Letter (Text, B, K - 1)),
     Subprogram_Variant => (Decreases => Size);

   function LE
     (Text : Symbols; A, B : BWT.Rotation; Size : Natural) return Boolean
   is (if Size = 0
       then True
       else
         LE (Text, A, B, Size - 1)
         and then (if Equal_Prefix (Text, A, B, Size - 1)
                   then
                     Letter (Text, A, Size - 1) <= Letter (Text, B, Size - 1)))
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length,
     Post               =>
       LE'Result
       = (for all K in 1 .. Size =>
            (if Equal_Prefix (Text, A, B, K - 1)
             then Letter (Text, A, K - 1) <= Letter (Text, B, K - 1))),
     Subprogram_Variant => (Decreases => Size);

   function Key_LE (Text : Symbols; A, B : BWT.Rotation) return Boolean
   is (LE (Text, A, B, 2 * Text'Length)
       and then (if Equal_Prefix (Text, A, B, 2 * Text'Length)
                 then BWT.Tie_LE (A, B, BWT.Later_First)))
   with
     Pre      =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length),
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Factorization (Text : Symbols; Rows : BWT.Table) return Boolean
   is (Factors.Layout (Rows, Text'Length)
       and then (for all P in Rows'Range =>
                   (if Rows (P).Offset > 0
                    then
                      not LE
                            (Text,
                             Rows (P),
                             (Rows (P).First, Rows (P).Length, 0),
                             2 * Text'Length)))
       and then (for all P in 2 .. Rows'Last =>
                   (if Rows (P).Offset = 0
                    then
                      LE
                        (Text,
                         Rows (P),
                         (Rows (P - 1).First, Rows (P - 1).Length, 0),
                         2 * Text'Length))))
   with Pre => Supported (Text);

   function Ordered
     (Text : Symbols; Rows : BWT.Table; SA : Numbers) return Boolean
   is (Factors.Layout (Rows, Text'Length)
       and then Permutation (SA)
       and then SA'Length = Text'Length
       and then (for all I in SA'Range =>
                   (for all J in I .. SA'Last =>
                      Key_LE (Text, Rows (SA (I)), Rows (SA (J))))))
   with Pre => Supported (Text);
   procedure Order_Laws (Text : Symbols; A, B : BWT.Rotation; Size : Natural)
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length,
     Post               =>
       Equal_Prefix (Text, A, B, Size) = Equal_Prefix (Text, B, A, Size)
       and then (LE (Text, A, B, Size) or else LE (Text, B, A, Size))
       and then (LE (Text, A, B, Size) and then LE (Text, B, A, Size))
                = Equal_Prefix (Text, A, B, Size),
     Subprogram_Variant => (Decreases => Size);

   procedure Prefix_Order
     (Text : Symbols; A, B : BWT.Rotation; Short, Long : Natural)
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Long <= 4 * BWT.Max_Length
       and then Short <= Long
       and then LE (Text, A, B, Long),
     Post               =>
       LE (Text, A, B, Short)
       and then (if Equal_Prefix (Text, A, B, Long)
                 then Equal_Prefix (Text, A, B, Short)),
     Subprogram_Variant => (Decreases => Long);

   procedure Transitive
     (Text : Symbols; A, B, C : BWT.Rotation; Size : Natural)
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then BWT.Valid (C, Text'Length)
       and then Size <= 4 * BWT.Max_Length
       and then LE (Text, A, B, Size)
       and then LE (Text, B, C, Size),
     Post               =>
       LE (Text, A, C, Size)
       and then (if Equal_Prefix (Text, A, C, Size)
                 then
                   Equal_Prefix (Text, A, B, Size)
                   and then Equal_Prefix (Text, B, C, Size)),
     Subprogram_Variant => (Decreases => Size);

   procedure Key_Transitive (Text : Symbols; A, B, C : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then BWT.Valid (C, Text'Length)
       and then Key_LE (Text, A, B)
       and then Key_LE (Text, B, C),
     Post => Key_LE (Text, A, C);

   procedure Key_Total (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length),
     Post =>
       (Key_LE (Text, A, B) or else Key_LE (Text, B, A))
       and then (if Key_LE (Text, A, B) and then Key_LE (Text, B, A)
                 then A.First + A.Offset = B.First + B.Offset);
   function Next_Rotation (R : BWT.Rotation) return BWT.Rotation
   is ((R.First,
        R.Length,
        (if R.Offset + 1 = R.Length then 0 else R.Offset + 1)))
   with Pre => R.Length > 0 and then R.Offset < R.Length;

   procedure Letter_Zero (Text : Symbols; R : BWT.Rotation)
   with
     Pre  => Supported (Text) and then BWT.Valid (R, Text'Length),
     Post => Letter (Text, R, 0) = Text (R.First + R.Offset);

   procedure Letter_Next (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K < 4 * BWT.Max_Length,
     Post =>
       BWT.Valid (Next_Rotation (R), Text'Length)
       and then Letter (Text, R, K + 1) = Letter (Text, Next_Rotation (R), K);

   procedure Order_Next (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K < 4 * BWT.Max_Length,
     Post =>
       Equal_Prefix (Text, A, B, K + 1)
       = (Letter (Text, A, 0) = Letter (Text, B, 0)
          and then Equal_Prefix
                     (Text, Next_Rotation (A), Next_Rotation (B), K))
       and then LE (Text, A, B, K + 1)
                = (Letter (Text, A, 0) < Letter (Text, B, 0)
                   or else (Letter (Text, A, 0) = Letter (Text, B, 0)
                            and then LE
                                       (Text,
                                        Next_Rotation (A),
                                        Next_Rotation (B),
                                        K)));

   procedure Same_Length_Extend
     (Text : Symbols; A, B : BWT.Rotation; H, Size : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then A.Length = B.Length
       and then H in A.Length .. 4 * BWT.Max_Length
       and then Size <= 4 * BWT.Max_Length
       and then Equal_Prefix (Text, A, B, H),
     Post => Equal_Prefix (Text, A, B, Size);

   --  The classifier propagates a comparison across a shared initial symbol.
   procedure Adjacent_Order (Text : Symbols; A : BWT.Rotation)
   with
     Pre  => Supported (Text) and then BWT.Valid (A, Text'Length),
     Post =>
       LE (Text, A, Next_Rotation (A), 2 * Text'Length)
       = (Letter (Text, A, 0) < Letter (Text, Next_Rotation (A), 0)
          or else (Letter (Text, A, 0) = Letter (Text, Next_Rotation (A), 0)
                   and then LE
                              (Text,
                               Next_Rotation (A),
                               Next_Rotation (Next_Rotation (A)),
                               2 * Text'Length)));
   function Count_Equal (Text : Symbols; Value, Size : Natural) return Natural
   is (if Size = 0
       then 0
       else
         Count_Equal (Text, Value, Size - 1)
         + Boolean'Pos (Symbol'Pos (Text (Size)) = Value))
   with
     Pre                => Supported (Text) and then Size <= Text'Length,
     Post               => Count_Equal'Result <= Size,
     Subprogram_Variant => (Decreases => Size);

   function Count_Less (Text : Symbols; Bound, Size : Natural) return Natural
   is (if Size = 0
       then 0
       else
         Count_Less (Text, Bound, Size - 1)
         + Boolean'Pos (Symbol'Pos (Text (Size)) < Bound))
   with
     Pre                => Supported (Text) and then Size <= Text'Length,
     Post               => Count_Less'Result <= Size,
     Subprogram_Variant => (Decreases => Size);

   procedure Count_Successor (Text : Symbols; Bound, Size : Natural)
   with
     Pre                =>
       Supported (Text)
       and then Size <= Text'Length
       and then Bound < BWT.Max_Length,
     Post               =>
       Count_Less (Text, Bound + 1, Size)
       = Count_Less (Text, Bound, Size) + Count_Equal (Text, Bound, Size),
     Subprogram_Variant => (Decreases => Size);

   procedure Count_Alphabet
     (Text : Symbols; Alphabet : Positive; Size : Natural)
   with
     Pre                =>
       Supported (Text)
       and then Size <= Text'Length
       and then (for all C of Text => Symbol'Pos (C) in 0 .. Alphabet - 1),
     Post               =>
       Count_Less (Text, 0, Size) = 0
       and then Count_Less (Text, Alphabet, Size) = Size,
     Subprogram_Variant => (Decreases => Size);
   --  Initial LMS seeds occupy each symbol bucket from right to left.
   --  Markers may be any natural values; only zero versus nonzero matters.
   function Seed_Input (Text : Symbols; Marks : Numbers) return Boolean
   is (Supported (Text)
       and then Marks'First = 1
       and then Marks'Length = Text'Length
       and then (for all C of Text =>
                   Symbol'Pos (C) in 0 .. BWT.Max_Length - 1));

   function Count_Marked
     (Text : Symbols; Marks : Numbers; Value, Size : Natural) return Natural
   is (if Size = 0
       then 0
       else
         Count_Marked (Text, Marks, Value, Size - 1)
         + Boolean'Pos
             (Marks (Size) > 0 and then Symbol'Pos (Text (Size)) = Value))
   with
     Pre                =>
       Seed_Input (Text, Marks) and then Size <= Text'Length,
     Post               =>
       Count_Marked'Result <= Count_Equal (Text, Value, Size),
     Subprogram_Variant => (Decreases => Size);

   procedure Count_Prefix (Text : Symbols; Value, Short, Long : Natural)
   with
     Pre                =>
       Supported (Text) and then Short <= Long and then Long <= Text'Length,
     Post               =>
       Count_Equal (Text, Value, Short) <= Count_Equal (Text, Value, Long),
     Subprogram_Variant => (Decreases => Long);

   procedure Count_Bounds (Text : Symbols; Lo, Hi, Size : Natural)
   with
     Pre                =>
       Supported (Text) and then Lo <= Hi and then Size <= Text'Length,
     Post               =>
       Count_Less (Text, Lo, Size) <= Count_Less (Text, Hi, Size),
     Subprogram_Variant => (Decreases => Size);

   procedure Marked_Prefix
     (Text : Symbols; Marks : Numbers; Value, Short, Long : Natural)
   with
     Pre                =>
       Seed_Input (Text, Marks)
       and then Short <= Long
       and then Long <= Text'Length,
     Post               =>
       Count_Marked (Text, Marks, Value, Short)
       <= Count_Marked (Text, Marks, Value, Long),
     Subprogram_Variant => (Decreases => Long);

   function Seed_Slot
     (Text : Symbols; Marks : Numbers; P : Positive) return Positive
   with
     Pre  =>
       Seed_Input (Text, Marks)
       and then P <= Text'Length
       and then Marks (P) > 0,
     Post =>
       Seed_Slot'Result <= Text'Length
       and then Seed_Slot'Result
                > Count_Less (Text, Symbol'Pos (Text (P)), Text'Length)
       and then Seed_Slot'Result
                <= Count_Less (Text, Symbol'Pos (Text (P)) + 1, Text'Length)
       and then Seed_Slot'Result
                + Count_Marked (Text, Marks, Symbol'Pos (Text (P)), P)
                = 1
                  + Count_Less (Text, Symbol'Pos (Text (P)) + 1, Text'Length);

   procedure Seed_Distinct (Text : Symbols; Marks : Numbers; P, Q : Positive)
   with
     Pre                =>
       Seed_Input (Text, Marks)
       and then P <= Text'Length
       and then Q <= Text'Length
       and then P /= Q
       and then Marks (P) > 0
       and then Marks (Q) > 0,
     Post               =>
       Seed_Slot (Text, Marks, P) /= Seed_Slot (Text, Marks, Q),
     Subprogram_Variant => (Decreases => P);
   procedure Seed_Distinct_Prefix
     (Text : Symbols; Marks : Numbers; P : Positive)
   with
     Pre  =>
       Seed_Input (Text, Marks)
       and then P <= Text'Length
       and then Marks (P) > 0,
     Post =>
       (for all Q in 1 .. P - 1 =>
          (if Marks (Q) > 0
           then Seed_Slot (Text, Marks, P) /= Seed_Slot (Text, Marks, Q)));
   --  Within one symbol bucket every L rotation precedes every S rotation.
   procedure Type_Separation (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Letter (Text, A, 0) = Letter (Text, B, 0)
       and then not LE (Text, A, Next_Rotation (A), 2 * Text'Length)
       and then LE (Text, B, Next_Rotation (B), 2 * Text'Length),
     Post => not LE (Text, B, A, 2 * Text'Length) and then Key_LE (Text, A, B);

   --  Singleton cycles occupy the gap between L and strict S rotations.
   procedure Singleton_Before_S (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then A.Length = 1
       and then Letter (Text, A, 0) = Letter (Text, B, 0)
       and then not LE (Text, Next_Rotation (B), B, 2 * Text'Length),
     Post => not LE (Text, B, A, 2 * Text'Length) and then Key_LE (Text, A, B);
   --  Fine-Wilf equality extension for either alphabet. The proof reuses
   --  the core byte theorem through equality-preserving binary projections.
   procedure Extend_Equality
     (Text : Symbols; A, B : BWT.Rotation; Size : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size in A.Length + B.Length .. 4 * BWT.Max_Length
       and then Equal_Prefix (Text, A, B, A.Length + B.Length),
     Post => Equal_Prefix (Text, A, B, Size);
   procedure Equal_Horizon (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Equal_Prefix (Text, A, B, 2 * Text'Length - 1),
     Post => Equal_Prefix (Text, A, B, 2 * Text'Length);

   procedure Prepend_Order (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then (Letter (Text, A, A.Length - 1)
                 < Letter (Text, B, B.Length - 1)
                 or else (Letter (Text, A, A.Length - 1)
                          = Letter (Text, B, B.Length - 1)
                          and then LE (Text, A, B, 2 * Text'Length))),
     Post => LE (Text, BWT.Previous (A), BWT.Previous (B), 2 * Text'Length);

   procedure Unprepend (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Letter (Text, A, A.Length - 1) = Letter (Text, B, B.Length - 1)
       and then LE (Text, BWT.Previous (A), BWT.Previous (B), 2 * Text'Length),
     Post => LE (Text, A, B, 2 * Text'Length);

   procedure Preceding_Equal (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Equal_Prefix (Text, A, B, 2 * Text'Length),
     Post => Letter (Text, A, A.Length - 1) = Letter (Text, B, B.Length - 1);

   procedure Shift_Equal (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Equal_Prefix (Text, A, B, 2 * Text'Length),
     Post =>
       Equal_Prefix
         (Text, BWT.Previous (A), BWT.Previous (B), 2 * Text'Length);
   procedure Equal_Wraps (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then Q in Rows'Range
       and then Equal_Prefix (Text, Rows (P), Rows (Q), 2 * Text'Length),
     Post => (Rows (P).Offset = 0) = (Rows (Q).Offset = 0);

   --  Predecessor induction preserves the complete key, including the
   --  later-first tie order when equal cycles wrap at their factor starts.
   procedure Shift_Letter (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= 4 * BWT.Max_Length,
     Post =>
       Letter (Text, BWT.Previous (R), K)
       = Letter (Text, R, (if K = 0 then R.Length - 1 else K - 1));

   procedure Induce_Order (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then Q in Rows'Range
       and then (Letter (Text, Rows (P), Rows (P).Length - 1)
                 < Letter (Text, Rows (Q), Rows (Q).Length - 1)
                 or else (Letter (Text, Rows (P), Rows (P).Length - 1)
                          = Letter (Text, Rows (Q), Rows (Q).Length - 1)
                          and then Key_LE (Text, Rows (P), Rows (Q)))),
     Post => Key_LE (Text, BWT.Previous (Rows (P)), BWT.Previous (Rows (Q)));
   procedure Factor_Chain (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then Q in Rows'Range
       and then P <= Q
       and then Rows (P).Offset = 0
       and then Rows (Q).Offset = 0,
     Post => LE (Text, Rows (Q), Rows (P), 2 * Text'Length);

   procedure Singleton_Order
     (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then Q in Rows'Range
       and then P <= Q
       and then Rows (P).Length = 1
       and then Rows (Q).Length = 1,
     Post => Text (Q) <= Text (P) and then Key_LE (Text, Rows (Q), Rows (P));

   --  Every non-singleton cycle has a strict L/S comparison at every position.
   procedure Strict_Type (Text : Symbols; Rows : BWT.Table; P : Positive)
   with
     Pre  =>
       Supported (Text)
       and then Factorization (Text, Rows)
       and then P in Rows'Range
       and then Rows (P).Length > 1,
     Post =>
       not Equal_Prefix
             (Text, Rows (P), Next_Rotation (Rows (P)), 2 * Text'Length);
end BWT_Induced.Cycles;
