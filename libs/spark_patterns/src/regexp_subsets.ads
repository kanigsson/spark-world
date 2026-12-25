--  Enumerate subsets of Glushkov positions. Neither the rows nor the
--  alphabet are retained by the final deterministic matcher.
with Regexp_Alphabets; use Regexp_Alphabets;
with Regexp_Positions; use Regexp_Positions;
with Regexp_Syntax;    use Regexp_Syntax;

package Regexp_Subsets
  with SPARK_Mode, Pure, Always_Terminates
is
   function Bounded (Code : Symbols) return Boolean
   is (Code'First = 1 and Code'Length in 1 .. State_Id'Last)
   with Inline;

   type Images
     (Upper    : Last_Chunk;
      Capacity : State_Id)
   is record
      Last : State_Id;
      Rows : Bank (0 .. Capacity, 0 .. Upper);
   end record;

   function Fits (V : Images; Code : Symbols) return Boolean
   is (V.Capacity > 0
       and then V.Last <= V.Capacity
       and then V.Upper = Code'Length / Width
       and then Code'First = 1)
   with Inline;
   function Initialized (V : Images; Code : Symbols) return Boolean
   is (Fits (V, Code) and then Same (View (V.Rows, 1), Start (Code)))
   with Ghost => Static;

   function Targets (Code : Symbols; X, Next : Frontier) return Boolean
   is (Fits (Code, Next)
       and then (for all B in Next'Range =>
                   Identical
                     (Next (B), Eligible (Project (Code, X, B), X (0) (0)))))
   with Ghost => Static, Pre => Fits (Code, X);

   procedure Transitions
     (Code : Symbols;
      V    : Images;
      I    : State_Id;
      Next : out Frontier;
      Stop : out Boolean)
   with
     Pre  =>
       Bounded (Code)
       and then Fits (V, Code)
       and then I <= V.Last
       and then Next'First = 0
       and then Next'Last = V.Upper,
     Post =>
       (Static =>
          Targets (Code, View (V.Rows, I), Next)
          and then Stop = Accepting (Code, View (V.Rows, I)));

   function Intersection
     (X : Frontier; A : Alphabet; K : Index; Y : Frontier) return Boolean
   is (Y'First = 0
       and then Y'Last = A.Upper
       and then (for all B in Y'Range =>
                   Identical (Y (B), Intersect (X (B), A.Value (K, B)))))
   with Ghost => Static, Pre => X'First = 0 and then X'Last = A.Upper;

   procedure Filter (X : Frontier; A : Alphabet; K : Index; Y : out Frontier)
   with
     Inline,
     Pre  =>
       X'First = 0
       and then X'Last = A.Upper
       and then Y'First = 0
       and then Y'Last = A.Upper,
     Post => (Static => Intersection (X, A, K, Y));

   function Discover (Code : Symbols; A : Alphabet) return Images
   with
     Pre  => Bounded (Code) and then A.Upper = Code'Length / Width,
     Post => Fits (Discover'Result, Code);
   pragma Postcondition (Static => Initialized (Discover'Result, Code));
end Regexp_Subsets;
