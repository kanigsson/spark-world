package body Float_Text.Arithmetic
  with SPARK_Mode
is
   procedure Product_Bounds
     (A, B, Min_A, Max_A, Min_B, Max_B : Valid_Big_Integer) is
   begin
      null;
   end Product_Bounds;
   procedure Combine (Base : Valid_Big_Integer; I, J : Natural)
   with
     Ghost,
     Pre  => I <= Natural'Last - J,
     Post => Base**(I + J) = Base**I * Base**J
   is
   begin
      null;
   end Combine;

   procedure Power_Order (A, B : Valid_Big_Integer; N : Natural) is
      Half : constant Natural := N / 2;
   begin
      if N > 0 then
         Power_Order (A, B, Half);
         Product_Bounds (A**Half, A**Half, 0, B**Half, 0, B**Half);
         Combine (A, Half, Half);
         Combine (B, Half, Half);
         if N mod 2 = 1 then
            Product_Bounds (A, A**(N - 1), 0, B, 0, B**(N - 1));
         end if;
      end if;
   end Power_Order;
   procedure Octets (N : Natural) is
      Half : constant Natural := N / 2;
   begin
      if N > 0 then
         Octets (Half);
         Combine (2, 3 * Half, 3 * Half);
         Combine (8, Half, Half);
         pragma
           Assert (Big_Integer'(2)**(6 * Half) = Big_Integer'(8)**(2 * Half));
         if N mod 2 = 1 then
            Combine (2, 6 * Half, 3);
            Combine (8, 2 * Half, 1);
            pragma Assert (3 * N = 6 * Half + 3);
            pragma Assert (Big_Integer'(2)**3 = 8);
            pragma Assert (Big_Integer'(2)**(3 * N) = Big_Integer'(8)**N);
         else
            pragma Assert (3 * N = 6 * Half);
         end if;
      end if;
   end Octets;
   procedure Join (A, B : Natural) is
   begin
      null;
   end Join;
   procedure Nonnegative_Quotient (A, B : Valid_Big_Integer) is
   begin
      null;
   end Nonnegative_Quotient;
   procedure Next_Bound (J : Natural) is
   begin
      for I in 0 .. 17 loop
         if I = J then
            return;
         end if;
      end loop;
   end Next_Bound;
end Float_Text.Arithmetic;
