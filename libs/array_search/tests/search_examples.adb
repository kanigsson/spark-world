package body Search_Examples
  with SPARK_Mode
is
   function Count (Data : Numbers; Target : Integer) return Natural is
      L : constant Natural := Ascending.Lower_Bound (Data, Target);
      U : constant Natural := Ascending.Upper_Bound (Data, Target);
   begin
      --  A reversed pair would put the element at U on both sides.
      if L > U then
         pragma Assert (Data (Data'First + U) < Target);
      elsif L < U then
         pragma Assert (Data (Data'First + L) = Target);
      end if;
      return U - L;
   end Count;
end Search_Examples;
