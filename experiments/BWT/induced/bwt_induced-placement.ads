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
       and then (for all P in Seen'Range => Seen (P) = 0)
       and then (for all C in 1 .. Bounds'Last - 1 =>
                   Model.Count_Marked (Text, Seen, C - 1, Text'Length) = 0);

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
   --  During S induction, old seed copies may remain in SA. Fresh slots
   --  alone form the inverse map. Base marks the protected L/singleton rows.
   --  S induction may temporarily retain an old LMS seed beside its new
   --  copy. Base records the L rows and singletons already installed at the
   --  bucket heads; Split is the end of that fixed prefix. Seen and Loc track
   --  installed rows, while Fresh distinguishes their slots from old seeds.
   --  Only old seeds may be overwritten. The count equation reserves enough
   --  tail slots to install each remaining S row exactly once.
   function Tail_State
     (Text                                                     : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh : Numbers)
      return Boolean
   is (Model.Seed_Input (Text, Marks)
       and then Model.Seed_Input (Text, Base)
       and then Model.Seed_Input (Text, Seen)
       and then Model.Seed_Input (Text, Fresh)
       and then Buckets (Text, Bounds)
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then (for all P of SA => P in 0 .. Text'Length)
       and then Split'First = 1
       and then Split'Length = Bounds'Length
       and then (for all C of Split => C in 1 .. Text'Length + 1)
       and then (for all C in 1 .. Bounds'Last - 1 =>
                   Split (C)
                   = Bounds (C)
                     + Model.Count_Marked (Text, Base, C - 1, Text'Length))
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then (for all C of Cursor => C in 1 .. Text'Length + 1)
       and then (for all C in Cursor'Range => Cursor (C) <= Bounds (C))
       and then Cursor (1) = Bounds (1)
       and then (for all C in 2 .. Bounds'Last =>
                   Cursor (C)
                   + Model.Count_Marked (Text, Seen, C - 2, Text'Length)
                   = Bounds (C)
                     + Model.Count_Marked (Text, Base, C - 2, Text'Length))
       and then Loc'First = 1
       and then Loc'Length = Text'Length
       and then (for all P in Text'Range =>
                   Base (P) <= 1
                   and then Seen (P) <= 1
                   and then (if Base (P) > 0
                             then Seen (P) > 0 and then Marks (P) = 0)
                   and then Loc (P) in 0 .. Text'Length
                   and then (Loc (P) > 0) = (Seen (P) > 0)
                   and then (if Loc (P) > 0
                             then
                               Fresh (Loc (P)) = 1
                               and then SA (Loc (P)) = P
                               and then In_Bucket (Text, Bounds, P, Loc (P))
                               and then (if Base (P) > 0
                                         then
                                           Loc (P)
                                           < Split (Symbol'Pos (Text (P)) + 1)
                                         else
                                           Loc (P)
                                           >= Cursor
                                                (Symbol'Pos (Text (P)) + 2))))
       and then (for all I in SA'Range =>
                   Fresh (I) <= 1
                   and then (if Fresh (I) > 0
                             then
                               SA (I) > 0
                               and then Seen (SA (I)) = 1
                               and then Loc (SA (I)) = I)
                   and then (if Fresh (I) = 0 and then SA (I) > 0
                             then
                               Marks (SA (I)) > 0
                               and then In_Bucket (Text, Bounds, SA (I), I))));

   procedure Start_Tail
     (Text                                   : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor : Numbers;
      Loc                                    : in out Numbers;
      Fresh                                  : out Numbers)
   with
     Pre  =>
       Occupied (Text, Marks, Bounds, SA, Split, Base, Loc)
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then Cursor = Bounds
       and then Fresh'First = 1
       and then Fresh'Length = Text'Length,
     Post =>
       Tail_State
         (Text, Marks, Bounds, Split, Base, SA, Cursor, Base, Loc, Fresh);

   procedure Free_Tail
     (Text                                                     : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh : Numbers;
      P                                                        : Positive)
   with
     Pre  =>
       Tail_State
         (Text, Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh)
       and then P in Text'Range
       and then Seen (P) = 0,
     Post =>
       Cursor (Symbol'Pos (Text (P)) + 2) >= 2
       and then Cursor (Symbol'Pos (Text (P)) + 2) - 1 in SA'Range
       and then Cursor (Symbol'Pos (Text (P)) + 2) - 1
                >= Split (Symbol'Pos (Text (P)) + 1)
       and then In_Bucket
                  (Text, Bounds, P, Cursor (Symbol'Pos (Text (P)) + 2) - 1)
       and then Fresh (Cursor (Symbol'Pos (Text (P)) + 2) - 1) = 0;

   procedure Inserted_Tail
     (Text                                                             :
        Symbols;
      Marks, Bounds, Split, Base, Before_SA, Before_Cursor, SA, Cursor :
        Numbers;
      Seen, Loc, Fresh                                                 :
        in out Numbers;
      P                                                                :
        Positive)
   with
     Pre  =>
       Tail_State
         (Text,
          Marks,
          Bounds,
          Split,
          Base,
          Before_SA,
          Before_Cursor,
          Seen,
          Loc,
          Fresh)
       and then P in Text'Range
       and then Seen (P) = 0
       and then Before_Cursor (Symbol'Pos (Text (P)) + 2) >= 2
       and then Before_Cursor (Symbol'Pos (Text (P)) + 2) - 1
                in Before_SA'Range
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then (for all I in SA'Range =>
                   SA (I)
                   = (if I = Before_Cursor (Symbol'Pos (Text (P)) + 2) - 1
                      then P
                      else Before_SA (I)))
       and then (for all C in Cursor'Range =>
                   Cursor (C)
                   = Before_Cursor (C)
                     - Boolean'Pos (C = Symbol'Pos (Text (P)) + 2)),
     Post =>
       Tail_State
         (Text, Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh)
       and then (for all Q in Seen'Range =>
                   Seen (Q) = (if Q = P then 1 else Seen'Old (Q)))
       and then (for all Q in Loc'Range =>
                   Loc (Q)
                   = (if Q = P
                      then Before_Cursor (Symbol'Pos (Text (P)) + 2) - 1
                      else Loc'Old (Q)))
       and then (for all I in Fresh'Range =>
                   Fresh (I)
                   = (if I = Before_Cursor (Symbol'Pos (Text (P)) + 2) - 1
                      then 1
                      else Fresh'Old (I)));
   procedure Finish_Tail
     (Text                                                     : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh : Numbers)
   with
     Pre  =>
       Tail_State
         (Text, Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh)
       and then (for all P in Text'Range => Seen (P) > 0),
     Post => Permutation (SA);
end BWT_Induced.Placement;
