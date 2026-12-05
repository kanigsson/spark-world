package body Float_Text.Format_Proof
  with SPARK_Mode
is
   procedure Check_Window
     (M, Left, Right, L_Code, H_Code, Lo, Hi : Bits;
      U                                      : Exponents.Binary_Exponent;
      Q                                      : Powers.Decimal_Power;
      Z, S                                   : Scaling.Shift_Count;
      Skew                                   : Boolean) is
   begin
      null;
   end Check_Window;
   procedure Window_Endpoints
     (M, Lo, Hi : Bits;
      U         : Exponents.Binary_Exponent;
      Q         : Powers.Decimal_Power;
      Skew      : Boolean)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Inside);
   begin
      null;
   end Window_Endpoints;
   procedure Multiply_Order (A, B, C : Valid_Big_Integer)
   with Pre => A <= B and then C >= 0, Post => A * C <= B * C
   is
   begin
      null;
   end Multiply_Order;

   procedure Interior
     (M         : Bits;
      U         : Exponents.Binary_Exponent;
      Q         : Powers.Decimal_Power;
      Skew      : Boolean;
      Lo, Y, Hi : Valid_Big_Integer)
   is
      P : constant Big_Integer :=
        Big_Integer'(2)**Integer'Max (0, 126 - U - Cache_Math.Binary_Log (Q));
      D : constant Big_Integer := Cache_Math.Denominator (Q);
   begin
      Multiply_Order (Lo * 8, Y * 8, P);
      Multiply_Order (Y * 8, Hi * 8, P);
      Multiply_Order (Lo * 8 * P, Y * 8 * P, D);
      Multiply_Order (Y * 8 * P, Hi * 8 * P, D);
   end Interior;
end Float_Text.Format_Proof;
