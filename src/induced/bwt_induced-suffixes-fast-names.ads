with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Groups;

private package BWT_Induced.Suffixes.Fast.Names
  with SPARK_Mode
is
   function Spaced (Pos : Slots; Capacity : Natural) return Boolean
   is (Pos'First = 1
       and then Pos'Last in 1 .. BWT.Max_Length / 2
       and then (for all P of Pos =>
                   P in 2 .. BWT.Max_Length - 1 and then P / 2 <= Capacity)
       and then (for all I in Pos'Range =>
                   (for all J in I + 1 .. Pos'Last =>
                      Pos (I) / 2 < Pos (J) / 2)))
   with Ghost;

   procedure Landmark_Spacing (Text : Numbers; Pos : Slots)
   with
     Ghost,
     Pre  => Finite.Landmarks (Text, Pos) and then Pos'Length > 0,
     Post => Spaced (Pos, Text'Length / 2);

   function Tagged_Seeds (Pos, List : Slots; Capacity : Natural) return Boolean
   is (Spaced (Pos, Capacity)
       and then List'First = 1
       and then List'Last = Pos'Last
       and then List (List'Last) < 0
       and then (for all V of List =>
                   V in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then (for some P of Pos => P = abs V))
       and then (for all P of Pos => (for some V of List => abs V = P))
       and then (for all I in List'Range =>
                   (for all J in I + 1 .. List'Last =>
                      abs List (I) /= abs List (J))))
   with Ghost;

   function Signed_Row (List : Slots; P : Positive) return Positive
   with
     Ghost,
     Pre  =>
       List'First = 1
       and then List'Last < BWT.Max_Length
       and then (for all V of List =>
                   V in 1 - BWT.Max_Length .. BWT.Max_Length - 1)
       and then (for some V of List => abs V = P),
     Post =>
       Signed_Row'Result in List'Range
       and then abs List (Signed_Row'Result) = P;

   function Starts_Group (List : Slots; First : Positive) return Boolean
   is (First = 1 or else List (First - 1) < 0)
   with
     Ghost,
     Pre      => List'First = 1 and then First in List'Range,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function End_Of_Group (List : Slots; I : Positive) return Positive
   is (if I = List'Last or else List (I) < 0
       then I
       else End_Of_Group (List, I + 1))
   with
     Ghost,
     Pre                => List'Last < BWT.Max_Length and then I in List'Range,
     Post               => End_Of_Group'Result in I .. List'Last,
     Subprogram_Variant => (Decreases => List'Last - I);

   procedure Group_Relation (List : Slots; I, J : Positive)
   with
     Ghost,
     Pre                =>
       List'Last < BWT.Max_Length
       and then I in List'Range
       and then J in I .. List'Last,
     Post               =>
       End_Of_Group (List, I) <= End_Of_Group (List, J)
       and then ((End_Of_Group (List, I) = End_Of_Group (List, J))
                 = (J <= End_Of_Group (List, I))),
     Subprogram_Variant => (Decreases => J - I);

   function Initial_Text (Pos, List : Slots; Capacity : Natural) return Numbers
   is ([for I in Pos'Range => End_Of_Group (List, Signed_Row (List, Pos (I)))])
   with Ghost, Pre => Tagged_Seeds (Pos, List, Capacity);

   function Mapped_Sorted
     (Text : Numbers; Pos, Rows : Slots; Capacity : Natural) return Boolean
   is (Spaced (Pos, Capacity)
       and then Text'First = 1
       and then Text'Last = Pos'Last
       and then Rows'First = 1
       and then Rows'Last = Pos'Last
       and then (for all V of Rows =>
                   V > 0 and then (for some P of Pos => V = P))
       and then (for all I in Rows'Range =>
                   (for all J in I + 1 .. Rows'Last =>
                      Rows (I) /= Rows (J)
                      and then Finite_LE
                                 (Text,
                                  Signed_Row (Pos, Rows (I)),
                                  Signed_Row (Pos, Rows (J))))))
   with Ghost;

   procedure Map_Order
     (Text : Numbers; Pos, A, Rows : Slots; Capacity : Natural)
   with
     Ghost,
     Pre  =>
       Spaced (Pos, Capacity)
       and then Finite.Sorted (Text, A)
       and then A'Last = Pos'Last
       and then Rows'First = 1
       and then Rows'Last = Pos'Last
       and then (for all I in Rows'Range => Rows (I) = Pos (A (I))),
     Post => Mapped_Sorted (Text, Pos, Rows, Capacity);

   procedure Index_Seeds (Pos : Slots; Index : out Slots)
   with
     Relaxed_Initialization => Index,
     Pre                    =>
       Index'First = 1
       and then Index'Last >= 0
       and then Spaced (Pos, Index'Last),
     Post                   =>
       (for all I in Pos'Range =>
          Index (Pos (I) / 2)'Initialized and then Index (Pos (I) / 2) = I);

   procedure Initial_Groups
     (Pos, List, Index : Slots;
      A, Rank          : out Slots;
      Open             : out Groups.Group_List;
      Count            : out Natural)
   with
     Relaxed_Initialization => (Index, A, Rank, Open),
     Pre                    =>
       Index'First = 1
       and then Index'Last >= 0
       and then Tagged_Seeds (Pos, List, Index'Last)
       and then (for all I in Pos'Range =>
                   Index (Pos (I) / 2)'Initialized
                   and then Index (Pos (I) / 2) = I)
       and then A'First = 1
       and then A'Last = Pos'Last
       and then Rank'First = 1
       and then Rank'Last = Pos'Last
       and then Open'First = 1
       and then Open'Last = Pos'Last / 2,
     Post                   =>
       A'Initialized
       and then Rank'Initialized
       and then (for all R of Rank => R in Pos'Range)
       and then (for all I in Pos'Range =>
                   Rank (I) = Initial_Text (Pos, List, Index'Last) (I))
       and then Groups.Descending (Open, Count, Pos'Last)
       and then (for all I in A'Range =>
                   A (I) in Pos'Range
                   and then Pos (A (I)) = abs List (I)
                   and then Rank (A (I))'Initialized
                   and then Rank (A (I)) = End_Of_Group (List, I))
       and then (for all G in 1 .. Count =>
                   (Open (G).First = 1 or else List (Open (G).First - 1) < 0)
                   and then Open (G).Last
                            = End_Of_Group (List, Open (G).First))
       and then (for all I in 1 .. List'Last - 1 =>
                   (if List (I) >= 0
                    then
                      (for some G in 1 .. Count =>
                         I in Open (G).First .. Open (G).Last - 1)));
end BWT_Induced.Suffixes.Fast.Names;
