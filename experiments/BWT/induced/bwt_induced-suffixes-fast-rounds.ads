with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Groups;
with BWT_Induced.Suffixes.Fast.Names;
with BWT_Induced.Suffixes.Fast.Pairs;
with BWT_Induced.Suffixes.Fast.Prefixes;
with BWT_Induced.Suffixes.Fast.Order;

private package BWT_Induced.Suffixes.Fast.Rounds
  with SPARK_Mode
is
   use type Order.Relation;

   function Permutation (A : Slots) return Boolean
   is (A'First = 1
       and then A'Last in 1 .. BWT.Max_Length / 2
       and then (for all P of A => P in A'Range)
       and then Pairs.Distinct (A))
   with Ghost;

   --  Ranks are class ends. A class occupies consecutive rows in A.
   function Classes (A, Rank : Slots) return Boolean
   is (Permutation (A)
       and then Rank'First = 1
       and then Rank'Last = A'Last
       and then (for all R of Rank => R in A'Range)
       and then (for all I in A'Range =>
                   Rank (A (I)) in I .. A'Last
                   and then (for all J in I .. A'Last =>
                               Rank (A (I)) <= Rank (A (J))
                               and then ((J <= Rank (A (I)))
                                         = (Rank (A (I)) = Rank (A (J)))))))
   with Ghost;

   function Active
     (A, Rank : Slots; Work : Groups.Group_List; Used : Natural) return Boolean
   is (Classes (A, Rank)
       and then Groups.Descending (Work, Used, A'Last)
       and then (for all G in 1 .. Used =>
                   Rank (A (Work (G).First)) = Work (G).Last
                   and then (Work (G).First = 1
                             or else Rank (A (Work (G).First - 1))
                                     = Work (G).First - 1))
       and then (for all I in A'Range =>
                   (if I < Rank (A (I))
                    then
                      (for some G in 1 .. Used =>
                         I in Work (G).First .. Work (G).Last - 1))))
   with Ghost, Relaxed_Initialization => Work;

   procedure Initial
     (Pos, List, A, Rank : Slots;
      Capacity           : Natural;
      Work               : Groups.Group_List;
      Used               : Natural)
   with
     Ghost,
     Relaxed_Initialization => Work,
     Pre                    =>
       Names.Tagged_Seeds (Pos, List, Capacity)
       and then A'First = 1
       and then A'Last = Pos'Last
       and then Rank'First = 1
       and then Rank'Last = A'Last
       and then (for all R of Rank => R in Pos'Range)
       and then (for all I in Pos'Range =>
                   Rank (I) = Names.Initial_Text (Pos, List, Capacity) (I))
       and then Groups.Descending (Work, Used, Pos'Last)
       and then (for all I in A'Range =>
                   A (I) in Pos'Range
                   and then Pos (A (I)) = abs List (I)
                   and then Rank (A (I)) = Names.End_Of_Group (List, I))
       and then (for all G in 1 .. Used =>
                   (Work (G).First = 1 or else List (Work (G).First - 1) < 0)
                   and then Work (G).Last
                            = Names.End_Of_Group (List, Work (G).First))
       and then (for all I in 1 .. List'Last - 1 =>
                   (if List (I) >= 0
                    then
                      (for some G in 1 .. Used =>
                         I in Work (G).First .. Work (G).Last - 1))),
     Post                   =>
       Active (A, Rank, Work, Used)
       and then Prefixes.Ranked
                  (Names.Initial_Text (Pos, List, Capacity), Rank, 1);

   procedure Done
     (Text    : Numbers;
      A, Rank : Slots;
      Work    : Groups.Group_List;
      Width   : Positive)
   with
     Ghost,
     Relaxed_Initialization => Work,
     Pre                    =>
       Active (A, Rank, Work, 0) and then Prefixes.Ranked (Text, Rank, Width),
     Post                   => Finite.Sorted (Text, A);

   procedure Ties_Short
     (Text    : Numbers;
      A, Rank : Slots;
      Work    : Groups.Group_List;
      Used    : Positive;
      Width   : Positive)
   with
     Ghost,
     Relaxed_Initialization => Work,
     Pre                    =>
       Active (A, Rank, Work, Used)
       and then Prefixes.Ranked (Text, Rank, Width),
     Post                   => Width < A'Length;

   function Improves (Before, After : Slots; Width : Positive) return Boolean
   is (Before'First = 1
       and then Before'Last in 1 .. BWT.Max_Length / 2
       and then After'First = 1
       and then After'Last = Before'Last
       and then (for all R of Before => R in Before'Range)
       and then (for all R of After => R in Before'Range)
       and then (for all I in Before'Range =>
                   (for all J in Before'Range =>
                      Prefixes.Numeric_Order (After (I), After (J))
                      = (if Before (I) /= Before (J)
                         then Prefixes.Numeric_Order (Before (I), Before (J))
                         else
                           Prefixes.Numeric_Order
                             (Prefixes.Second (Before, I, Width),
                              Prefixes.Second (Before, J, Width))))))
   with Ghost;

   procedure Extend (Text : Numbers; Before, After : Slots; Width : Positive)
   with
     Ghost,
     Pre  =>
       Prefixes.Ranked (Text, Before, Width)
       and then Width <= BWT.Max_Length
       and then Improves (Before, After, Width),
     Post => Prefixes.Ranked (Text, After, 2 * Width);

   procedure Step
     (A, Rank   : in out Slots;
      Open      : in out Groups.Group_List;
      Count     : in out Natural;
      Span      : Positive;
      Key       : out Slots;
      Following : out Groups.Group_List)
   with
     Always_Terminates,
     Relaxed_Initialization => (Open, Key, Following),
     Pre                    =>
       Active (A, Rank, Open, Count)
       and then Count > 0
       and then Span <= A'Last
       and then Key'First = 1
       and then Key'Last = A'Last
       and then Following'First = 1
       and then Following'Last = Open'Last,
     Post                   =>
       Active (A, Rank, Open, Count) and then Improves (Rank'Old, Rank, Span);
end BWT_Induced.Suffixes.Fast.Rounds;
