with Pattern_Bytes;
--  Glushkov position semantics. A letter is identified by its own
--  token index, so even equal letters in different operands are distinct.
--  Position zero is the initial state, before any letter was consumed.

with Regexp_Syntax; use Regexp_Syntax;

package Regexp_Positions
  with SPARK_Mode, Pure, Always_Terminates
is
   Width        : constant := 64;
   subtype Bit is Natural range 0 .. Width - 1;
   subtype Chunk is Natural range 0 .. Natural'Last / Width;
   type Mask is array (Bit) of Boolean with Pack;
   Zero         : constant Mask := [others => False];
   Initial_Mask : constant Mask := [0 => True, others => False];
   type Frontier is array (Chunk range <>) of Mask;

   function Identical (X, Y : Mask) return Boolean
   is (X = Y)
   with Annotate => (GNATprove, Logical_Equal), Inline;
   function Same (X, Y : Frontier) return Boolean
   is (X'First = Y'First
       and then X'Last = Y'Last
       and then (for all I in X'Range => Identical (X (I), Y (I))))
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   function Fits (Code : Symbols; A : Frontier) return Boolean
   is (Code'First = 1 and A'First = 0 and A'Last = Code'Length / Width)
   with Inline;

   --  For an active set A, project a fragment's end positions onto
   --  A and its follow relation onto A times one output word.
   type Effect is record
      Nullable    : Boolean;
      First       : Mask;
      Marked_Last : Boolean;
      Targets     : Mask;
   end record;

   function Epsilon return Effect
   is ((True, Zero, False, Zero));
   function None return Effect
   is ((False, Zero, False, Zero));

   function Choose (X, Y : Effect) return Effect
   is ((X.Nullable or Y.Nullable,
        X.First or Y.First,
        X.Marked_Last or Y.Marked_Last,
        X.Targets or Y.Targets))
   with Inline;

   function Join (X, Y : Effect) return Effect
   is ((X.Nullable and Y.Nullable,
        (if X.Nullable then X.First or Y.First else X.First),
        Y.Marked_Last or (Y.Nullable and X.Marked_Last),
        X.Targets or Y.Targets or (if X.Marked_Last then Y.First else Zero)))
   with Inline;

   function Multiply (X : Effect; Q : Multiplier) return Effect
   is ((X.Nullable or Q in Star | Maybe,
        X.First,
        X.Marked_Last,
        (if Q in Star | Plus and X.Marked_Last
         then X.Targets or X.First
         else X.Targets)))
   with Inline;

   function Project (Code : Symbols; A : Frontier; B : Chunk) return Effect
   with Pre => Fits (Code, A) and then B in A'Range;

   function Eligible (E : Effect; Start : Boolean) return Mask
   is (if Start then E.Targets or E.First else E.Targets)
   with Inline;
   function Final (E : Effect; Start : Boolean) return Boolean
   is (E.Marked_Last or (Start and E.Nullable))
   with Inline;

   function Test
     (Code : Symbols; C : Character; B : Chunk; J : Bit) return Boolean
   is (B * Width + J in Code'Range
       and then Code (B * Width + J).Op = Letter
       and then Pattern_Bytes.Contains (Code (B * Width + J).Bytes, C));

   function Letters (Code : Symbols; C : Character; B : Chunk) return Mask
   with
     Post =>
       (Static =>
          (for all J in Bit => Letters'Result (J) = Test (Code, C, B, J)));

   function Start (Code : Symbols) return Frontier
   is ([for I in 0 .. Code'Length / Width =>
          (if I = 0 then Initial_Mask else Zero)])
   with Pre => Code'First = 1, Post => Fits (Code, Start'Result);

   function One (X : Mask) return Frontier
   is ([0 => X])
   with Inline;
   function Intersect (X, Y : Mask) return Mask
   is (X and Y)
   with Inline;
   function Delta_Word
     (Code : Symbols; A : Frontier; C : Character; B : Chunk) return Mask
   is (Intersect
         (Eligible (Project (Code, A, B), A (0) (0)), Letters (Code, C, B)))
   with Pre => Fits (Code, A) and then B in A'Range;

   function Move (Code : Symbols; A : Frontier; C : Character) return Frontier
   with Pre => Fits (Code, A), Post => Fits (Code, Move'Result);
   pragma
     Postcondition
       (Static =>
          (for all B in A'Range =>
             Identical (Move'Result (B), Delta_Word (Code, A, C, B))));

   function Reached
     (Code : Symbols; Text : String; N : Natural) return Frontier
   is (if N = 0
       then Start (Code)
       else
         Move (Code, Reached (Code, Text, N - 1), Text (Text'First + (N - 1))))
   with
     Ghost              => Static,
     Pre                => Code'First = 1 and N <= Text'Length,
     Post               => Fits (Code, Reached'Result),
     Subprogram_Variant => (Decreases => N);

   function Accepting (Code : Symbols; A : Frontier) return Boolean
   is (Code'Length = 0 or else Final (Project (Code, A, 0), A (0) (0)))
   with Pre => Fits (Code, A);
   --  GNAT defines an empty pattern to match every string.

   function Language (Code : Symbols; Text : String) return Boolean
   is (Accepting (Code, Reached (Code, Text, Text'Length)))
   with Ghost => Static, Pre => Code'First = 1;

   function Linear (Code : Symbols) return Boolean
   is (Code'Length > 0
       and then (for all T of Code => T.Op = Letter and T.Repeat = Once));

   function Simulate (Code : Symbols; Text : String) return Boolean
   with
     Pre  => Code'First = 1,
     Post => (Static => Simulate'Result = Language (Code, Text));
private
   --  The ghost child compares the traversal with a single output
   --  position. Keep the packed recurrence private to this family.
   function Leaf (I : Positive; A : Frontier; B : Chunk) return Effect
   with
     Pre  => I / Width in A'Range,
     Inline,
     Post =>
       (Static =>
          not Leaf'Result.Nullable
          and Leaf'Result.Marked_Last = A (I / Width) (I mod Width)
          and Leaf'Result.Targets = Zero
          and (for all J in Bit =>
                 Leaf'Result.First (J) = (B * Width + J = I)));

   type Fragment is record
      Value   : Effect;
      Through : Natural;
   end record;

   --  The grammar folds products within sums. Through includes the
   --  closing delimiter, whose multiplier applies to the entire sum.
   function Denotation
     (Code      : Symbols;
      A         : Frontier;
      B         : Chunk;
      Offset    : Natural;
      Sum, Term : Effect) return Fragment
   with
     Ghost              => Static,
     Pre                =>
       Fits (Code, A) and B in A'Range and Offset <= Code'Length,
     Post               => Denotation'Result.Through in Offset .. Code'Length,
     Subprogram_Variant => (Increases => Offset);

   function Denotation
     (Code      : Symbols;
      A         : Frontier;
      B         : Chunk;
      Offset    : Natural;
      Sum, Term : Effect) return Fragment
   is (if Offset = Code'Length
       then (Choose (Sum, Term), Offset)
       else
         (declare
            I : constant Positive := Offset + 1;
            T : constant Symbol := Code (I);
          begin
            (case T.Op is
               when Letter =>
                 Denotation
                   (Code,
                    A,
                    B,
                    I,
                    Sum,
                    Join (Term, Multiply (Leaf (I, A, B), T.Repeat))),
               when Open   =>
                 (declare
                    Child : constant Fragment :=
                      Denotation (Code, A, B, I, None, Epsilon);
                  begin
                    Denotation
                      (Code,
                       A,
                       B,
                       Child.Through,
                       Sum,
                       Join (Term, Child.Value))),
               when Close  => (Multiply (Choose (Sum, Term), T.Repeat), I),
               when Bar    =>
                 Denotation (Code, A, B, I, Choose (Sum, Term), Epsilon))));

   procedure Lemma_Root (Code : Symbols; A : Frontier; B : Chunk)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Fits (Code, A) and then B in A'Range,
     Post   =>
       Project (Code, A, B) = Denotation (Code, A, B, 0, None, Epsilon).Value;
end Regexp_Positions;
