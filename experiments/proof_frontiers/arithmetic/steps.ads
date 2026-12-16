with Interfaces;

package Steps
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Word is Interfaces.Unsigned_64;
   use type Word;
   Radix : constant := 10;
   Pairs : constant := 10;

   -- The generator chooses the smallest even digit cap covering Word'Last.
   function Length (V : Word; Limit : Positive) return Positive
   is (if V < Radix or else Limit = 1
       then 1
       else 1 + Length (V / Radix, Limit - 1))
   with
     Ghost,
     Post               => Length'Result <= Limit,
     Subprogram_Variant => (Decreases => Limit);

   function Places (V : Word) return Positive
   with Post => Places'Result = Length (V, 2 * Pairs);

   -- Multiplication intentionally wraps in Word, including in the model.
   function Shift (V : Word; N : Natural) return Word
   is (if N = 0 then V else Shift (V, N - 1) * (Radix * Radix))
   with Ghost, Subprogram_Variant => (Decreases => N);

   function Scale (V : Word; N : Natural) return Word
   with Pre => N <= Pairs, Post => Scale'Result = Shift (V, N);
end Steps;
