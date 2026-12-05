with Float_Text.Cache_Math;

private package Float_Text.Powers
  with SPARK_Mode
is
   subtype Product is Interfaces.Unsigned_128;
   pragma
     Compile_Time_Error (Product'Size /= 128, "128-bit integers required");
   use type Product;
   type Entry_Value is record
      M                    : Product range 2**66 .. 2**67 - 1;
      Tail                 : Bits;
      Shift                : Integer range -1200 .. 1100;
      Integral, Tail_Exact : Boolean;
   end record;
   subtype Decimal_Power is Integer range -341 .. 325;
   function Lookup (Q : Decimal_Power) return Entry_Value
   with
     Inline,
     Post =>
       (if Q = -1
        then
          Lookup'Result
          = (16#66666666666666666#, 16#6666666666666666#, -70, False, False));

   function Scaled_Floor (Q : Decimal_Power) return Product
   is (declare
         V : constant Entry_Value := Lookup (Q);
       begin
         Interfaces.Shift_Left (V.M, 61)
         or Product (Interfaces.Shift_Right (V.Tail, 3)))
   with Inline;
   use type Cache_Math.Big.Big_Integer;
   function Stored_Numerator
     (V : Entry_Value) return Cache_Math.Big.Valid_Big_Integer
   is ((Cache_Math.Wide_Words.To_Big_Integer (V.M)
        * 2**64
        + Cache_Math.Words.To_Big_Integer (V.Tail)
        + (if V.Tail_Exact then Cache_Math.Big.Big_Integer'(7) else 8))
       / 8)
   with Ghost;

   procedure Check_Entry (Q : Decimal_Power)
   with Ghost, Post => Stored_Numerator (Lookup (Q)) = Cache_Math.Rounded (Q);
end Float_Text.Powers;
