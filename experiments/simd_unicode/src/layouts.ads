with Interfaces; use Interfaces;
with Vectors;    use Vectors;

package Layouts
  with SPARK_Mode, Always_Terminates
is
   subtype Key is Natural range 0 .. 4095;
   subtype Pattern is Natural range 0 .. 208;
   type Step is record
      Id    : Pattern;
      Count : Positive range 3 .. 12;
   end record
   with Pack, Size => 16;
   type Index_Table is array (Key) of Step;
   type Masks is array (Pattern) of Bytes;

   --  Bit i is set when byte i ends a character. Every key has a
   --  bounded entry, even when the mask cannot arise on valid input.
   type Decoder is record
      Lookup : Index_Table;
      Gather : Masks;
   end record;
   subtype Span is Positive range 1 .. 4;
   subtype Group_Size is Positive range 3 .. 8;
   --  Entry J counts bytes or words through the first J characters.
   type Stops is array (0 .. 8) of Natural range 0 .. 16;

   function Limit (Id : Pattern) return Span
   is (if Id < 64 then 2 elsif Id < 145 then 3 else 4);
   function Count (Id : Pattern) return Group_Size
   is (if Id < 64 then 6 elsif Id < 145 then 4 else 3);
   function Stride (Id : Pattern) return Span
   is (if Id < 64 then 2 else 4);
   function Ends (K : Key; I : Natural) return Boolean
   is ((Unsigned_16 (K) and Shift_Left (1, I)) /= 0);
   --  The longest possible character is four bytes. A missing end bit
   --  at that distance need not be tested after validation.
   function Gap (K : Key; I : Natural) return Span
   is (if Ends (K, I)
       then 1
       elsif Ends (K, I + 1)
       then 2
       elsif Ends (K, I + 2)
       then 3
       else 4)
   with Pre => I <= 11;

   function Bounded (Id : Pattern; P : Stops) return Boolean
   is (P (0) = 0
       and (for all J in 1 .. Count (Id) =>
              P (J) - P (J - 1) in 1 .. Limit (Id)
              and P (J) <= J * Limit (Id)))
   with Ghost;

   type Widths is array (1 .. 6) of Span;

   function Unpack (Id : Pattern) return Widths
   is (if Id < 64
       then
         (1 + Id mod 2,
          1 + Id / 2 mod 2,
          1 + Id / 4 mod 2,
          1 + Id / 8 mod 2,
          1 + Id / 16 mod 2,
          1 + Id / 32)
       elsif Id < 145
       then
         (1 + (Id - 64) mod 3,
          1 + (Id - 64) / 3 mod 3,
          1 + (Id - 64) / 9 mod 3,
          1 + (Id - 64) / 27,
          1,
          1)
       else
         (1 + (Id - 145) mod 4,
          1 + (Id - 145) / 4 mod 4,
          1 + (Id - 145) / 16,
          1,
          1,
          1))
   with
     Post => (for all J in 1 .. Count (Id) => Unpack'Result (J) <= Limit (Id));

   function Positions (Id : Pattern) return Stops
   with
     Post =>
       Bounded (Id, Positions'Result)
       and then (for all J in 1 .. Count (Id) =>
                   Positions'Result (J)
                   = Positions'Result (J - 1) + Unpack (Id) (J));
   function Fits (K : Key; S : Step; P : Stops) return Boolean
   is (Bounded (S.Id, P)
       and then S.Count = P (Count (S.Id))
       and then (for all J in 1 .. Count (S.Id) =>
                   P (J - 1) <= 11
                   and then P (J) - P (J - 1) = Gap (K, P (J - 1))))
   with Ghost;
   function Reversal (M : Bytes; Base, A, B, D : Natural) return Boolean
   is (M (Base) = Unsigned_8 (B - 1)
       and then (if D >= 2
                 then
                   M (Base + 1)
                   = (if B - A >= 2 then Unsigned_8 (B - 2) else 255))
       and then (if D >= 3
                 then
                   M (Base + 2)
                   = (if B - A >= 3 then Unsigned_8 (B - 3) else 255))
       and then (if D >= 4
                 then
                   M (Base + 3)
                   = (if B - A >= 4 then Unsigned_8 (B - 4) else 255)))
   with Ghost, Pre => D in 1 .. 4 and Base <= 16 - D and A < B and B <= 16;
   function Gathers (Id : Pattern; M : Bytes; P : Stops) return Boolean
   is (Bounded (Id, P)
       and then (for all J in 1 .. Count (Id) =>
                   Reversal
                     (M,
                      (J - 1) * Stride (Id),
                      P (J - 1),
                      P (J),
                      Stride (Id))))
   with Ghost;
   function Build return Decoder
   with
     Post =>
       (for all K in Key =>
          Fits
            (K,
             Build'Result.Lookup (K),
             Positions (Build'Result.Lookup (K).Id)))
       and (for all Id in Pattern =>
              Gathers (Id, Build'Result.Gather (Id), Positions (Id)));

   subtype Pack_Key is Natural range 0 .. 255;
   type Pack_Masks is array (Pack_Key) of Bytes;
   --  Extra bytes beyond one per input word, at most eight on both paths.
   type Counts is array (Pack_Key) of Natural range 0 .. 8;
   type Encoder is record
      Scatter : Pack_Masks;
      Extra   : Counts;
   end record;
   function Build (Pairs : Boolean) return Encoder;
end Layouts;
