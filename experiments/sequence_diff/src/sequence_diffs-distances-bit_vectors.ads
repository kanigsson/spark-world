with Diff_Bit_Blocks;

generic
package Sequence_Diffs.Distances.Bit_Vectors with SPARK_Mode, Pure is
   type Pattern (<>) is private;

   function Source (P : Pattern) return Sequence
   with Ghost;
   function Ready (P : Pattern) return Boolean
   with Ghost;

   function Compile (A : Sequence) return Pattern
   with
     Global => null,
     Pre    => A'Length <= Max_Length,
     Post   =>
       Ready (Compile'Result)
       and then Source (Compile'Result) = A
       and then Source (Compile'Result)'First = 1;

   function Distance (P : Pattern; B : Sequence) return Natural
   with
     Global => null,
     Pre    => Ready (P) and then B'Length <= Max_Length,
     Post   =>
       Distance'Result
       = Optimum (Source (P), B, Source (P)'Length, B'Length, Levenshtein);

private
   use Diff_Bit_Blocks;
   subtype Slot is Natural range 0 .. Width;
   type Symbols is array (1 .. Width) of Symbol;
   type Masks is array (1 .. Width) of Word;
   type Dictionary is record
      Used : Slot := 0;
      Keys : Symbols := [others => Default_Element];
      Bits : Masks := [others => 0];
   end record;
   type Tables is array (Positive range <>) of Dictionary;
   type Pattern (Length, Blocks : Count) is record
      Input : Sequence (1 .. Length);
      Table : Tables (1 .. Blocks);
   end record;

   function Source (P : Pattern) return Sequence
   is (P.Input);
   function Block_Count (Length : Count) return Count
   is ((Length + Width - 1) / Width);
   function Offset (Block : Positive) return Natural
   is ((Block - 1) * Width)
   with Pre => Block <= Block_Count (Max_Length);
   function Size (A : Sequence; Block : Positive) return Positive
   is (Natural'Min (Width, A'Length - Offset (Block)))
   with Pre => A'Length <= Max_Length and then Block <= Block_Count (A'Length);
   function Item (A : Sequence; Block : Positive; K : Bit_Index) return Symbol
   is (A (A'First + (Offset (Block) + K)))
   with
     Pre =>
       A'Length <= Max_Length
       and then Block <= Block_Count (A'Length)
       and then K < Size (A, Block);

   function Represents
     (A : Sequence; Block : Positive; T : Dictionary) return Boolean
   is ((for all K in 0 .. Size (A, Block) - 1 =>
          (for some E in 1 .. T.Used => T.Keys (E) = Item (A, Block, K)))
       and then (for all E in 1 .. T.Used =>
                   (for all K in 0 .. Size (A, Block) - 1 =>
                      Bit (T.Bits (E), K)
                      = (T.Keys (E) = Item (A, Block, K)))))
   with
     Ghost,
     Pre => A'Length <= Max_Length and then Block <= Block_Count (A'Length);

   function Ready (P : Pattern) return Boolean
   is (P.Input'Length <= Max_Length
       and then P.Blocks = Block_Count (P.Input'Length)
       and then (for all K in P.Table'Range =>
                   Represents (P.Input, K, P.Table (K))));
end Sequence_Diffs.Distances.Bit_Vectors;
