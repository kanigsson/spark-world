with Text_Lines;      use Text_Lines;
with Line_Alignments; use Line_Alignments;
with Merge_Cuts;      use Merge_Cuts;
with Spark_Diffs;     use Spark_Diffs;

package Merge_Paths
  with SPARK_Mode, Always_Terminates
is
   type Point is record
      B, L, R : Size;
   end record;
   Origin : constant Point := (0, 0, 0);
   function Precedes (A, B : Point) return Boolean
   is (A.B <= B.B and then A.L <= B.L and then A.R <= B.R);
   type Path is array (Natural range <>) of Point;

   function Covers (P : Path; Finish : Point) return Boolean
   is (P'First = 0
       and then P'Last in 1 .. 2 * Size'Last + 1
       and then P (0) = Origin
       and then P (P'Last) = Finish
       and then (for all I in P'Range =>
                   Precedes (P (I), Finish)
                   and then (if I > 0 then Precedes (P (I - 1), P (I)))));

   function Lines (Text : String) return Boundaries
   with
     Pre  => Text'First = 1 and then Text'Length <= Max_Bytes,
     Post => Indexed (Text, Lines'Result) and then Frames (Text, Lines'Result);

   function Alignment (Base, Side : String; B, S : Boundaries) return Matches
   with
     Pre  => Indexed (Base, B) and then Indexed (Side, S),
     Post =>
       Ordered (Alignment'Result, B'Last, S'Last)
       and then (for all Pair of Alignment'Result =>
                   Same_Line (Base, B, Pair.X, Side, S, Pair.Y));

   function Gaps (P : Matches; N, M : Size) return Cut_Map
   with
     Pre  => Ordered (P, N, M),
     Post => Fits (Gaps'Result, N, M) and then Model (Gaps'Result, P, N, M);

   function Sorted (E : Boundaries) return Boolean
   is (E'First = 0
       and then E'Last in 0 .. Size'Last
       and then E (0) = 0
       and then (for all I in E'Range =>
                   E (I) <= Size'Last
                   and then (if I > 0 then E (I - 1) <= E (I))));

   function Join (B, L, R : Boundaries; LC, RC : Cut_Map) return Path
   with
     Pre  =>
       Sorted (B)
       and then Sorted (L)
       and then Sorted (R)
       and then Fits (LC, B'Last, L'Last)
       and then Fits (RC, B'Last, R'Last),
     Post =>
       Covers (Join'Result, (B (B'Last), L (L'Last), R (R'Last)))
       and then Join'Result'Last = LC'Last
       and then (for all I in 1 .. LC'Last =>
                   Join'Result (I)
                   = (if LC (I).Enabled and RC (I).Enabled
                      then
                        (B (I / 2), L (LC (I).Position), R (RC (I).Position))
                      else Join'Result (I - 1)));

   function Aligned_Path
     (Base, Left, Right : String; B, L, R : Boundaries) return Path
   is (Join
         (B,
          L,
          R,
          Gaps (Alignment (Base, Left, B, L), B'Last, L'Last),
          Gaps (Alignment (Base, Right, B, R), B'Last, R'Last)))
   with
     Pre  =>
       Indexed (Base, B)
       and then Indexed (Left, L)
       and then Indexed (Right, R),
     Post =>
       Covers (Aligned_Path'Result, (Base'Length, Left'Length, Right'Length));

   function Supported (Text : String) return Boolean
   is (Text'First = 1 and then Text'Length <= Max_Bytes);

   function Plan (Base, Left, Right : String) return Path
   is (Aligned_Path
         (Base, Left, Right, Lines (Base), Lines (Left), Lines (Right)))
   with
     Pre  =>
       Supported (Base) and then Supported (Left) and then Supported (Right),
     Post => Covers (Plan'Result, (Base'Length, Left'Length, Right'Length));
end Merge_Paths;
