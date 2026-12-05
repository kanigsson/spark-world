with Float_Text.Powers;
with Float_Text.Cache_Math;

private package Float_Text.Scaling
  with SPARK_Mode, Always_Terminates
is
   type Power is record
      High, Correction : Bits;
   end record;
   Tenth : constant Power :=
     (16#CCCC_CCCC_CCCC_CCCD#, 16#3333_3333_3333_3333#);
   --  With B = 2**64 the cached numerator is B * High - Correction.
   function Cached (Q : Powers.Decimal_Power) return Power
   with Inline, Post => (if Q = -1 then Cached'Result = Tenth);

   use type Cache_Math.Big.Big_Integer;
   function Numerator (C : Power) return Cache_Math.Big.Valid_Big_Integer
   is (Cache_Math.Words.To_Big_Integer (C.High)
       * 2**64
       - Cache_Math.Words.To_Big_Integer (C.Correction))
   with Ghost;
   procedure Check_Cache (Q : Powers.Decimal_Power)
   with Ghost, Post => Numerator (Cached (Q)) = Cache_Math.Rounded (Q);

   subtype Shift_Count is Natural range 0 .. 63;

   --  Let K = X*High - floor(X*Correction/B) in Unsigned_128.
   --  Divide K by 2**(65+S). Encode quotient j as 2*j for residues
   --  zero or one, and as 2*j+1 for every other residue.
   subtype Wide is Powers.Product;
   use type Wide;
   function Corrected (X : Bits; C : Power) return Wide
   is (Wide (X)
       * Wide (C.High)
       - Interfaces.Shift_Right (Wide (X) * Wide (C.Correction), 64))
   with Ghost;

   function Boundary_Code (K : Wide; S : Shift_Count) return Bits
   is (declare
         B : constant Natural := 65 + S;
         Q : constant Wide := Interfaces.Shift_Right (K, B);
       begin
         2
         * Bits (Q)
         + Boolean'Pos ((K and (Interfaces.Shift_Left (Wide'(1), B) - 1)) > 1))
   with Ghost;

   function Full_Scale (X : Bits; C : Power; S : Shift_Count) return Bits
   with Ghost;

   procedure Expand_Full_Scale (X : Bits; C : Power; S : Shift_Count)
   with
     Ghost,
     Post => Full_Scale (X, C, S) = Boundary_Code (Corrected (X, C), S);

   function Scale (X : Bits; C : Power; S : Shift_Count) return Bits
   with
     Post =>
       Scale'Result = Full_Scale (X, C, S)
       and then Scale'Result <= (Interfaces.Shift_Right (Bits'Last, S) or 1),
     Inline;

   --  These domains have also been certified against the exact power of ten.
   function Scale_Aligned (X : Bits; C : Power; S : Shift_Count) return Bits
   is (Scale (X, C, S))
   with Pre => X mod 512 = 0 or else (X mod 16 = 0 and S >= 8), Inline;
end Float_Text.Scaling;
