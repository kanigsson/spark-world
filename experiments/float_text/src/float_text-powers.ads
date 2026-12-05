private package Float_Text.Powers
  with SPARK_Mode, Pure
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
end Float_Text.Powers;
