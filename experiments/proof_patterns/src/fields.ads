with Interfaces; use Interfaces;

package Fields
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Distance is Natural range 0 .. 15;

   function Extract
     (X : Unsigned_16; Offset, Width : Distance) return Unsigned_16
   with
     Pre  => Width <= 16 - Offset,
     Post => Extract'Result = (X / 2**Offset) mod 2**Width;

   function Round_Down (X : Unsigned_16; Bits : Distance) return Unsigned_16
   with Post => Round_Down'Result = (X / 2**Bits) * 2**Bits;
end Fields;
