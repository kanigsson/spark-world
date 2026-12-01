with BWT_Induced.Cycles;

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
   with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
package BWT_Induced.Placement with SPARK_Mode, Ghost is
   function Buckets (Text : Symbols; Bounds : Numbers) return Boolean
   is (Model.Supported (Text)
       and then Bounds'First = 1
       and then Bounds'Length in 2 .. BWT.Max_Length + 1
       and then (for all C of Text => Symbol'Pos (C) in 0 .. Bounds'Length - 2)
       and then (for all C in Bounds'Range =>
                   Bounds (C)
                   = 1 + Model.Count_Less (Text, C - 1, Text'Length)));

   function In_Bucket
     (Text : Symbols; Bounds : Numbers; P, I : Positive) return Boolean
   is (I
       in Bounds (Symbol'Pos (Text (P)) + 1)
        .. Bounds (Symbol'Pos (Text (P)) + 2) - 1)
   with Pre => Buckets (Text, Bounds) and then P in Text'Range;

   function Seeded (Text : Symbols; Marks, Bounds, SA : Numbers) return Boolean
   is (Model.Seed_Input (Text, Marks)
       and then Buckets (Text, Bounds)
       and then Partial_Permutation (SA)
       and then SA'Length = Text'Length
       and then (for all I in SA'Range =>
                   (if SA (I) > 0
                    then
                      Marks (SA (I)) > 0
                      and then In_Bucket (Text, Bounds, SA (I), I)
                      and then I
                               + Model.Count_Marked
                                   (Text,
                                    Marks,
                                    Symbol'Pos (Text (SA (I))),
                                    Text'Length)
                               >= Bounds (Symbol'Pos (Text (SA (I))) + 2)))
       and then (for all P in Text'Range =>
                   (if Marks (P) > 0
                    then (for some I in SA'Range => SA (I) = P))));

   --  Newly inserted positions occupy bucket heads; the original seeds stay
   --  in the bucket suffixes. Loc records a bijection with occupied slots.
   function Occupied
     (Text : Symbols; Marks, Bounds, SA, Cursor, Seen, Loc : Numbers)
      return Boolean
   is (Model.Seed_Input (Text, Marks)
       and then Model.Seed_Input (Text, Seen)
       and then Buckets (Text, Bounds)
       and then Partial_Permutation (SA)
       and then SA'Length = Text'Length
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then Loc'First = 1
       and then Loc'Length = Text'Length
       and then (for all C in Cursor'Range =>
                   Cursor (C) in 1 .. Text'Length + 1)
       and then Cursor (Cursor'Last) = Bounds (Bounds'Last)
       and then (for all C in 1 .. Bounds'Last - 1 =>
                   Cursor (C)
                   = Bounds (C)
                     + Model.Count_Marked (Text, Seen, C - 1, Text'Length))
       and then (for all P in Text'Range =>
                   Seen (P) <= 1
                   and then (if Marks (P) > 0 then Seen (P) = 0)
                   and then Loc (P) in 0 .. Text'Length
                   and then (Loc (P) > 0)
                            = (Marks (P) > 0 or else Seen (P) > 0)
                   and then (if Loc (P) > 0
                             then
                               SA (Loc (P)) = P
                               and then In_Bucket (Text, Bounds, P, Loc (P))
                               and then (if Marks (P) > 0
                                         then
                                           Loc (P)
                                           + Model.Count_Marked
                                               (Text,
                                                Marks,
                                                Symbol'Pos (Text (P)),
                                                Text'Length)
                                           >= Bounds
                                                (Symbol'Pos (Text (P)) + 2)
                                         else
                                           Loc (P)
                                           < Cursor
                                               (Symbol'Pos (Text (P)) + 1))))
       and then (for all I in SA'Range =>
                   (if SA (I) > 0 then Loc (SA (I)) = I)));

   procedure Marked_Change
     (Text          : Symbols;
      Before, After : Numbers;
      P             : Positive;
      Value, Size   : Natural)
   with
     Pre                =>
       Model.Seed_Input (Text, Before)
       and then Model.Seed_Input (Text, After)
       and then P in Text'Range
       and then Size <= Text'Length
       and then Before (P) = 0
       and then After (P) > 0
       and then (for all Q in Text'Range =>
                   (if Q /= P then Before (Q) = After (Q))),
     Post               =>
       Model.Count_Marked (Text, After, Value, Size)
       = Model.Count_Marked (Text, Before, Value, Size)
         + Boolean'Pos (P <= Size and then Symbol'Pos (Text (P)) = Value),
     Subprogram_Variant => (Decreases => Size);

   procedure Disjoint_Counts
     (Text : Symbols; A, B : Numbers; Value, Size : Natural)
   with
     Pre                =>
       Model.Seed_Input (Text, A)
       and then Model.Seed_Input (Text, B)
       and then Size <= Text'Length
       and then (for all P in Text'Range => A (P) = 0 or else B (P) = 0),
     Post               =>
       Model.Count_Marked (Text, A, Value, Size)
       + Model.Count_Marked (Text, B, Value, Size)
       <= Model.Count_Equal (Text, Value, Size),
     Subprogram_Variant => (Decreases => Size);

   procedure Same_Bucket (Text : Symbols; Bounds : Numbers; P, Q, I : Positive)
   with
     Pre  =>
       Buckets (Text, Bounds)
       and then P in Text'Range
       and then Q in Text'Range
       and then In_Bucket (Text, Bounds, P, I)
       and then In_Bucket (Text, Bounds, Q, I),
     Post => Text (P) = Text (Q);

   procedure Later_Bucket
     (Text : Symbols; Bounds : Numbers; P, Q, I : Positive)
   with
     Pre  =>
       Buckets (Text, Bounds)
       and then P in Text'Range
       and then Q in Text'Range
       and then Text (P) > Text (Q)
       and then In_Bucket (Text, Bounds, Q, I),
     Post => I < Bounds (Symbol'Pos (Text (P)) + 1);

   procedure Original_Seeds (Text : Symbols; Marks, Bounds, SA : Numbers)
   with
     Pre  =>
       Model.Seed_Input (Text, Marks)
       and then Buckets (Text, Bounds)
       and then Partial_Permutation (SA)
       and then SA'Length = Text'Length
       and then (for all I in SA'Range =>
                   (if SA (I) > 0
                    then
                      Marks (SA (I)) > 0
                      and then I = Model.Seed_Slot (Text, Marks, SA (I))))
       and then (for all P in Text'Range =>
                   (if Marks (P) > 0
                    then SA (Model.Seed_Slot (Text, Marks, P)) = P)),
     Post => Seeded (Text, Marks, Bounds, SA);

   procedure Start
     (Text                      : Symbols;
      Marks, Bounds, SA, Cursor : Numbers;
      Seen, Loc                 : out Numbers)
   with
     Pre  =>
       Seeded (Text, Marks, Bounds, SA)
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then Cursor = Bounds
       and then Seen'First = 1
       and then Seen'Length = Text'Length
       and then Loc'First = 1
       and then Loc'Length = Text'Length,
     Post =>
       Occupied (Text, Marks, Bounds, SA, Cursor, Seen, Loc)
       and then (for all P in Seen'Range => Seen (P) = 0);

   procedure Coverage
     (Text : Symbols; Marks, Bounds, SA, Cursor, Seen, Loc : Numbers)
   with
     Pre  => Occupied (Text, Marks, Bounds, SA, Cursor, Seen, Loc),
     Post =>
       (for all P in Text'Range =>
          (if Marks (P) > 0 or else Seen (P) > 0
           then (for some I in SA'Range => SA (I) = P)));

   procedure Free_Head
     (Text                                 : Symbols;
      Marks, Bounds, SA, Cursor, Seen, Loc : Numbers;
      P                                    : Positive)
   with
     Pre  =>
       Occupied (Text, Marks, Bounds, SA, Cursor, Seen, Loc)
       and then P in Text'Range
       and then Marks (P) = 0
       and then Seen (P) = 0,
     Post =>
       Cursor (Symbol'Pos (Text (P)) + 1) in SA'Range
       and then SA (Cursor (Symbol'Pos (Text (P)) + 1)) = 0
       and then In_Bucket
                  (Text, Bounds, P, Cursor (Symbol'Pos (Text (P)) + 1));
   procedure Inserted
     (Text                                                : Symbols;
      Marks, Bounds, Before_SA, Before_Cursor, SA, Cursor : Numbers;
      Seen, Loc                                           : in out Numbers;
      P                                                   : Positive)
   with
     Pre  =>
       Occupied (Text, Marks, Bounds, Before_SA, Before_Cursor, Seen, Loc)
       and then P in Text'Range
       and then Marks (P) = 0
       and then Seen (P) = 0
       and then Before_Cursor (Symbol'Pos (Text (P)) + 1) in Before_SA'Range
       and then Before_SA (Before_Cursor (Symbol'Pos (Text (P)) + 1)) = 0
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then (for all I in SA'Range =>
                   SA (I)
                   = (if I = Before_Cursor (Symbol'Pos (Text (P)) + 1)
                      then P
                      else Before_SA (I)))
       and then (for all C in Cursor'Range =>
                   Cursor (C)
                   = Before_Cursor (C)
                     + Boolean'Pos (C = Symbol'Pos (Text (P)) + 1)),
     Post =>
       Occupied (Text, Marks, Bounds, SA, Cursor, Seen, Loc)
       and then (for all Q in Seen'Range =>
                   Seen (Q) = (if Q = P then 1 else Seen'Old (Q)))
       and then (for all Q in Loc'Range =>
                   Loc (Q)
                   = (if Q = P
                      then Before_Cursor (Symbol'Pos (Text (P)) + 1)
                      else Loc'Old (Q)));
   function Tail_Counts
     (Text : Symbols; Bounds, Tail, Emitted : Numbers) return Boolean
   is (for all C in 1 .. Bounds'Last - 1 =>
         Model.Count_Marked (Text, Emitted, C - 1, Text'Length)
         = Bounds (C + 1) - Tail (C + 1))
   with
     Pre      =>
       Model.Seed_Input (Text, Emitted)
       and then Bounds'First = 1
       and then Bounds'Length >= 2
       and then Tail'First = 1
       and then Tail'Length = Bounds'Length,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   --  Only fixed L/singleton entries and the induced S tails own slots.
   --  Old LMS seeds can still be present in the gap without owning them.
   function Tail_State
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers)
      return Boolean
   is (Model.Seed_Input (Text, Marks)
       and then Model.Seed_Input (Text, Fixed)
       and then Model.Seed_Input (Text, Emitted)
       and then Buckets (Text, Bounds)
       and then Heads'First = 1
       and then Heads'Length = Bounds'Length
       and then Tail'First = 1
       and then Tail'Length = Bounds'Length
       and then Loc'First = 1
       and then Loc'Length = Text'Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then (for all C in 1 .. Bounds'Last - 1 =>
                   Heads (C)
                   = Bounds (C)
                     + Model.Count_Marked (Text, Fixed, C - 1, Text'Length)
                   and then Tail (C + 1) in Heads (C) .. Bounds (C + 1))
       and then Tail_Counts (Text, Bounds, Tail, Emitted)
       and then (for all P in Text'Range =>
                   (if Fixed (P) > 0 then Emitted (P) = 0)
                   and then (if Fixed (P) > 0 or else Emitted (P) > 0
                             then
                               Loc (P) in SA'Range
                               and then SA (Loc (P)) = P
                               and then In_Bucket (Text, Bounds, P, Loc (P))
                               and then (if Fixed (P) > 0
                                         then
                                           Loc (P)
                                           < Heads (Symbol'Pos (Text (P)) + 1)
                                         else
                                           Loc (P)
                                           >= Tail
                                                (Symbol'Pos (Text (P)) + 2))))
       and then (for all I in SA'Range =>
                   (if SA (I) > 0
                    then
                      SA (I) in Text'Range
                      and then In_Bucket (Text, Bounds, SA (I), I)
                      and then (if Marks (SA (I)) = 0
                                then
                                  (Fixed (SA (I)) > 0
                                   or else Emitted (SA (I)) > 0)
                                  and then Loc (SA (I)) = I))))
   with Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Read_Tails
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers)
   with
     Pre  =>
       Tail_State (Text, Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail),
     Post =>
       (Model.Seed_Input (Text, Marks)
        and then Model.Seed_Input (Text, Fixed)
        and then Model.Seed_Input (Text, Emitted)
        and then Buckets (Text, Bounds)
        and then Heads'First = 1
        and then Heads'Length = Bounds'Length
        and then Tail'First = 1
        and then Tail'Length = Bounds'Length
        and then Loc'First = 1
        and then Loc'Length = Text'Length
        and then SA'First = 1
        and then SA'Length = Text'Length
        and then (for all C in 1 .. Bounds'Last - 1 =>
                    Heads (C)
                    = Bounds (C)
                      + Model.Count_Marked (Text, Fixed, C - 1, Text'Length)
                    and then Tail (C + 1) in Heads (C) .. Bounds (C + 1))

        and then (for all P in Text'Range =>
                    (if Fixed (P) > 0 then Emitted (P) = 0)
                    and then (if Fixed (P) > 0 or else Emitted (P) > 0
                              then
                                Loc (P) in SA'Range
                                and then SA (Loc (P)) = P
                                and then In_Bucket (Text, Bounds, P, Loc (P))
                                and then (if Fixed (P) > 0
                                          then
                                            Loc (P)
                                            < Heads (Symbol'Pos (Text (P)) + 1)
                                          else
                                            Loc (P)
                                            >= Tail
                                                 (Symbol'Pos (Text (P)) + 2))))
        and then (for all I in SA'Range =>
                    (if SA (I) > 0
                     then
                       SA (I) in Text'Range
                       and then In_Bucket (Text, Bounds, SA (I), I)
                       and then (if Marks (SA (I)) = 0
                                 then
                                   (Fixed (SA (I)) > 0
                                    or else Emitted (SA (I)) > 0)
                                   and then Loc (SA (I)) = I))));

   procedure Start_Tails
     (Text                                       : Symbols;
      Marks, Bounds, Heads, Fixed, Loc, SA, Tail : Numbers;
      Emitted                                    : out Numbers)
   with
     Pre  =>
       Occupied (Text, Marks, Bounds, SA, Heads, Fixed, Loc)
       and then Tail'First = 1
       and then Tail'Length = Bounds'Length
       and then Tail = Bounds
       and then Emitted'First = 1
       and then Emitted'Length = Text'Length,
     Post =>
       Tail_State (Text, Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail)
       and then (for all P of Emitted => P = 0);

   procedure Tail_Room
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers;
      P                                                   : Positive)
   with
     Pre  =>
       Tail_State (Text, Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail)
       and then P in Text'Range
       and then Fixed (P) = 0
       and then Emitted (P) = 0,
     Post =>
       Tail (Symbol'Pos (Text (P)) + 2) > Heads (Symbol'Pos (Text (P)) + 1)
       and then Tail (Symbol'Pos (Text (P)) + 2) - 1 in SA'Range
       and then In_Bucket
                  (Text, Bounds, P, Tail (Symbol'Pos (Text (P)) + 2) - 1)
       and then (for all Q in Text'Range =>
                   (if Fixed (Q) > 0 or else Emitted (Q) > 0
                    then Loc (Q) /= Tail (Symbol'Pos (Text (P)) + 2) - 1));

   procedure Inserted_Tail
     (Text                                                          : Symbols;
      Marks, Bounds, Heads, Fixed, Before_SA, Before_Tail, SA, Tail : Numbers;
      Emitted, Loc                                                  :
        in out Numbers;
      P                                                             : Positive)
   with
     Pre  =>
       Tail_State
         (Text,
          Marks,
          Bounds,
          Heads,
          Fixed,
          Emitted,
          Loc,
          Before_SA,
          Before_Tail)
       and then P in Text'Range
       and then Fixed (P) = 0
       and then Emitted (P) = 0
       and then Before_Tail (Symbol'Pos (Text (P)) + 2) - 1 in Before_SA'Range
       and then Before_Tail (Symbol'Pos (Text (P)) + 2)
                > Heads (Symbol'Pos (Text (P)) + 1)
       and then In_Bucket
                  (Text,
                   Bounds,
                   P,
                   Before_Tail (Symbol'Pos (Text (P)) + 2) - 1)
       and then (for all Q in Text'Range =>
                   (if Fixed (Q) > 0 or else Emitted (Q) > 0
                    then
                      Loc (Q) /= Before_Tail (Symbol'Pos (Text (P)) + 2) - 1))
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Tail'First = 1
       and then Tail'Length = Bounds'Length
       and then (for all I in SA'Range =>
                   SA (I)
                   = (if I = Before_Tail (Symbol'Pos (Text (P)) + 2) - 1
                      then P
                      else Before_SA (I)))
       and then (for all C in Tail'Range =>
                   Tail (C)
                   = Before_Tail (C)
                     - Boolean'Pos (C = Symbol'Pos (Text (P)) + 2)),
     Post =>
       Tail_State (Text, Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail)
       and then (for all Q in Text'Range =>
                   Emitted (Q) = (if P = Q then 1 else Emitted'Old (Q))
                   and then Loc (Q)
                            = (if P = Q
                               then Tail (Symbol'Pos (Text (P)) + 2)
                               else Loc'Old (Q)));

   procedure Finish_Tails
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers)
   with
     Pre  =>
       Tail_State (Text, Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail)
       and then (for all P in Text'Range =>
                   Fixed (P) > 0 or else Emitted (P) > 0),
     Post => Permutation (SA);
end BWT_Induced.Placement;
