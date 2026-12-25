--  Bytes with identical predicates at all letter positions share one
--  transition column. There are at most 256 different columns.
with Regexp_Syntax;    use Regexp_Syntax;
with Regexp_Positions; use Regexp_Positions;

package Regexp_Alphabets
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Index is Natural range 0 .. 255;
   type Mapping is array (Character) of Index with Component_Size => 8;

   --  Rows have one word per 64 token positions. Use the same operations
   --  to intern a new input column and a newly reached subset of positions.
   subtype State_Id is Natural range 0 .. 4_095;
   subtype Last_Chunk is Chunk range 0 .. State_Id'Last / Width;
   type Bank is array (State_Id range <>, Last_Chunk range <>) of Mask;

   function View (M : Bank; I : State_Id) return Frontier
   is ([for B in M'Range (2) => M (I, B)])
   with
     Ghost => Static,
     Pre   => I in M'Range (1),
     Post  =>
       View'Result'First = M'First (2) and View'Result'Last = M'Last (2);

   function Compatible (M : Bank; X : Frontier) return Boolean
   is (M'First (1) = 0
       and then M'First (2) = 0
       and then M'Last (2) >= 0
       and then X'First = 0
       and then X'Last = M'Last (2))
   with Inline;

   --  Return Last + 1 for a missing row. Completeness of the lookup is
   --  unnecessary for correctness. Only a certified edge may be emitted.
   function Lookup (M : Bank; Last : State_Id; X : Frontier) return Natural
   with
     Pre  => Compatible (M, X) and then Last <= M'Last (1),
     Post => Lookup'Result <= Last + 1;
   pragma
     Postcondition
       (Static =>
          (if Lookup'Result <= Last then Same (View (M, Lookup'Result), X)));

   procedure Put (M : in out Bank; I : State_Id; X : Frontier)
   with
     Pre  => Compatible (M, X) and then I <= M'Last (1),
     Post =>
       (Static =>
          Same (View (M, I), X)
          and then (for all J in 0 .. I - 1 =>
                      Same (View (M, J), View (M'Old, J))));

   type Alphabet (Upper : Last_Chunk) is record
      Last  : Index;
      Map   : Mapping;
      Value : Bank (0 .. Index'Last, 0 .. Upper);
   end record;

   function Column (Code : Symbols; C : Character) return Frontier
   is ([for B in 0 .. Code'Length / Width => Letters (Code, C, B)])
   with
     Ghost => Static,
     Post  =>
       Column'Result'First = 0 and Column'Result'Last = Code'Length / Width;

   function Represents (A : Alphabet; Code : Symbols) return Boolean
   is (A.Upper = Code'Length / Width
       and then (for all C in Character =>
                   A.Map (C) <= A.Last
                   and then Same
                              (View (A.Value, A.Map (C)), Column (Code, C))))
   with Ghost => Static;

   function Partition (Code : Symbols) return Alphabet
   with
     Pre  => Code'First = 1 and Code'Length / Width in Last_Chunk,
     Post => Partition'Result.Upper = Code'Length / Width;
   pragma Postcondition (Static => Represents (Partition'Result, Code));
end Regexp_Alphabets;
