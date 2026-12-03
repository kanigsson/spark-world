with Float_Text.Powers;

private package Float_Text.Scaling
  with SPARK_Mode, Always_Terminates
is
   type Power is record
      High, Correction : Bits;
   end record;
   --  With B = 2**64 the cached numerator is B * High - Correction.
   function Cached (Q : Powers.Decimal_Power) return Power
   with Inline;

   subtype Shift_Count is Natural range 0 .. 63;

   --  Let K = X*High - floor(X*Correction/B) in Unsigned_128.
   --  Divide K by 2**(65+S). Encode quotient j as 2*j for residues
   --  zero or one, and as 2*j+1 for every other residue.
   function Full_Scale (X : Bits; C : Power; S : Shift_Count) return Bits
   with Ghost;

   function Scale (X : Bits; C : Power; S : Shift_Count) return Bits
   with
     Post =>
       Scale'Result = Full_Scale (X, C, S)
       and then Scale'Result <= (Interfaces.Shift_Right (Bits'Last, S) or 1),
     Inline;

   --  These domains have also been certified against the exact power of ten.
   function Scale_Cached
     (X : Bits; Q : Powers.Decimal_Power; S : Shift_Count) return Bits
   is (Scale (X, Cached (Q), S))
   with Pre => X mod 512 = 0 or else (X mod 16 = 0 and S >= 8), Inline;
end Float_Text.Scaling;
