with BWT_Induced.Suffixes.Fast.Landmark_Order;
with BWT_Induced.Suffixes.Fast.Finite;

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
package BWT_Induced.Suffixes.Fast.Classification with SPARK_Mode is
   function Admissible (T : Symbols; K : Positive) return Boolean
   is (T'First = 1
       and then T'Length < BWT.Max_Length
       and then K <= BWT.Max_Length
       and then (for all V of T => Symbol'Pos (V) in 0 .. K - 1))
   with Ghost;

   function Keys (T : Symbols) return Numbers
   is ([for I in T'Range => Symbol'Pos (T (I)) + 1])
   with Ghost, Pre => Admissible (T, BWT.Max_Length);

   type Counts is array (Boolean, Boolean) of Natural;
   type Histogram is array (Natural range <>) of Counts;

   subtype Bins is Bucket_Values;

   function Exact_Counts
     (Text : Numbers; Hist : Histogram; From : Positive := 2) return Boolean
   is (Text'First = 1
       and then Text'Length in 2 .. BWT.Max_Length - 1
       and then From in 2 .. Text'Last + 1
       and then Hist'First = 0
       and then Hist'Last in 0 .. BWT.Max_Length - 1
       and then (for all C in Hist'Range =>
                   (for all L in Boolean =>
                      (for all Prev in Boolean =>
                         Hist (C) (L, Prev)
                         = Finite.Occ (Text, From, C + 1, L, Prev)))))
   with Ghost;

   procedure Scan
     (T    : Symbols;
      K    : Positive;
      Hist : out Histogram;
      SA   : out Slots;
      M    : out Natural)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       Admissible (T, K)
       and then T'Length >= 2
       and then SA'First = 1
       and then SA'Length = T'Length
       and then Hist'First = 0
       and then Hist'Last = K - 1,
     Post                   =>
       M = Finite.Seeds (Keys (T), 2)
       and then M <= T'Length / 2
       and then Exact_Counts (Keys (T), Hist)
       and then (for all I in T'Last - M + 1 .. T'Last =>
                   SA (I)'Initialized
                   and then SA (I) in 2 .. T'Last
                   and then Finite.Seed (Keys (T), SA (I))
                   and then Finite.Seeds (Keys (T), SA (I) + 1) = T'Last - I)
       and then (for all I in T'Last - M + 1 .. T'Last - 1 =>
                   SA (I) + 1 < SA (I + 1))
       and then (for all P in 2 .. T'Last =>
                   (if Finite.Seed (Keys (T), P)
                    then
                      SA (T'Last - Finite.Seeds (Keys (T), P + 1))'Initialized
                      and then SA (T'Last - Finite.Seeds (Keys (T), P + 1)) = P
                      and then Finite.Seeds (Keys (T), P + 1) < M));

   procedure Trim (T : Symbols; First : Positive; Hist : in out Histogram)
   with
     Pre  =>
       Hist'First = 0
       and then Hist'Last in 0 .. BWT.Max_Length - 1
       and then Admissible (T, Hist'Last + 1)
       and then First in 2 .. T'Last
       and then Exact_Counts (Keys (T), Hist)
       and then Finite.Seed (Keys (T), First),
     Post => Exact_Counts (Keys (T), Hist, First + 1);

   procedure Bucket_Bounds
     (T : Symbols; Hist : Histogram; Head, Tail : out Bins)
   with
     Relaxed_Initialization => (Head, Tail),
     Pre                    =>
       Hist'First = 0
       and then Hist'Last in 0 .. BWT.Max_Length - 1
       and then Admissible (T, Hist'Last + 1)
       and then T'Length >= 2
       and then Exact_Counts (Keys (T), Hist)
       and then Head'First = 0
       and then Head'Last = Hist'Last
       and then Tail'First = 0
       and then Tail'Last = Hist'Last,
     Post                   =>
       Head'Initialized
       and then Tail'Initialized
       and then (for all C in Hist'Range =>
                   Head (C) = Finite.Through (Keys (T), 1, C) + 1
                   and then Tail (C) = Finite.Through (Keys (T), 1, C + 1));

   subtype Cursors is Channel_Values;

   procedure Open_Queues
     (T                       : Symbols;
      First                   : Positive;
      Hist                    : Histogram;
      Write, End_At           : out Cursors;
      Seed_End                : out Bins;
      Left_Total, Right_Total : out Natural)
   with
     Relaxed_Initialization => (Write, End_At, Seed_End),
     Pre                    =>
       Hist'First = 0
       and then Hist'Last in 0 .. BWT.Max_Length - 1
       and then Admissible (T, Hist'Last + 1)
       and then First in 2 .. T'Last
       and then Exact_Counts (Keys (T), Hist, First + 1)
       and then Write'First (1) = 0
       and then Write'Last (1) = Hist'Last
       and then Write'First (2) = False
       and then Write'Last (2) = True
       and then End_At'First (1) = 0
       and then End_At'Last (1) = Hist'Last
       and then End_At'First (2) = False
       and then End_At'Last (2) = True
       and then Seed_End'First = 0
       and then Seed_End'Last = Hist'Last,
     Post                   =>
       Write'Initialized
       and then End_At'Initialized
       and then Seed_End'Initialized
       and then Left_Total
                = Finite.Population
                    (Keys (T), First + 1, Hist'Last + 1, Finite.Left)
       and then Right_Total
                = Finite.Population
                    (Keys (T), First + 1, Hist'Last + 1, Finite.Right)
       and then Left_Total + Right_Total = T'Length - First
       and then Finite.Seeds (Keys (T), First + 1) <= Left_Total
       and then (for all C in Hist'Range =>
                   Write (C, True)
                   = Finite.Population (Keys (T), First + 1, C, Finite.Left)
                     + 1
                   and then Write (C, False)
                            = Finite.Population
                                (Keys (T), First + 1, C, Finite.Right)
                              + 1
                   and then Seed_End (C)
                            = Finite.Population
                                (Keys (T), First + 1, C + 1, Finite.Left)
                   and then End_At (C, False)
                            = Finite.Population
                                (Keys (T), First + 1, C + 1, Finite.Right)
                   and then End_At (C, True)
                            = Finite.Population
                                (Keys (T), First + 1, C + 1, Finite.Seeds_Only)
                              + Boolean'Pos (Symbol'Pos (T (First)) <= C));
   function Filled (SA : Slots; Lo, Hi : Integer) return Boolean
   is (Lo in 0 .. SA'Last
       and then Hi in Lo .. SA'Last
       and then (for all R in Lo + 1 .. Hi => SA (R)'Initialized))
   with
     Ghost,
     Relaxed_Initialization => SA,
     Pre                    => SA'First = 1 and then SA'Last < BWT.Max_Length;

   procedure Place_Seeds
     (T : Symbols; Pos : Slots; Seed_End : in out Bins; SA : out Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       Seed_End'First = 0
       and then Seed_End'Last in 0 .. BWT.Max_Length - 1
       and then Admissible (T, Seed_End'Last + 1)
       and then Finite.Landmarks (Keys (T), Pos)
       and then (for all I in Pos'Range =>
                   (for all J in I + 1 .. Pos'Last => Pos (I) < Pos (J)))
       and then Pos'Length > 0
       and then SA'First = 1
       and then SA'Last = T'Last
       and then (for all C in Seed_End'Range =>
                   Seed_End (C)
                   = Finite.Population
                       (Keys (T), Pos (1) + 1, C + 1, Finite.Left)),
     Post                   =>
       (for all C in Seed_End'Range =>
          Seed_End (C)
          = Finite.Seed_Cursor (Keys (T), Pos (1), Pos (1) + 1, C + 1)
          and then Filled
                     (SA,
                      Seed_End (C),
                      Finite.Population
                        (Keys (T), Pos (1) + 1, C + 1, Finite.Left)))
       and then (for all J in 2 .. Pos'Last =>
                   (declare
                      R : constant Integer :=
                        Finite.Seed_Cursor
                          (Keys (T), Pos (1), Pos (J) + 1, Keys (T) (Pos (J)));
                    begin
                      R in SA'Range
                      and then SA (R)'Initialized
                      and then SA (R) = Pos (J)));
   procedure Reseed
     (T            : Symbols;
      Pos, Ordered : Slots;
      Hist         : Histogram;
      Tail         : Bins;
      SA           : out Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       Hist'First = 0
       and then Hist'Last in 0 .. BWT.Max_Length - 1
       and then Admissible (T, Hist'Last + 1)
       and then Tail'First = 0
       and then Tail'Last = Hist'Last
       and then SA'First = 1
       and then SA'Last = T'Last
       and then Landmark_Order.Sorted (Keys (T), Pos, Ordered)
       and then Exact_Counts (Keys (T), Hist, Pos (1) + 1)
       and then (for all C in Tail'Range =>
                   Tail (C) = Finite.Through (Keys (T), 1, C + 1)),
     Post                   =>
       SA'Initialized and then Landmark_Order.O.Seeded (Keys (T), SA);
end BWT_Induced.Suffixes.Fast.Classification;
