package body Scalars
  with SPARK_Mode
is
   function Project (V : Values; F : Field; Signed : Boolean) return Vector is
      Bits : Vector := [others => Signed and Read (V, F (F'Last))];
   begin
      for I in 1 .. F'Length loop
         Bits (I) := Read (V, F (F'First + I - 1));
         pragma
           Loop_Invariant
             (for all J in 1 .. I => Bits (J) = Read (V, F (F'First + J - 1)));
      end loop;
      return Bits;
   end Project;

   procedure Same_Value (V, W : Values; F, G : Field; Signed : Boolean) is
      A : constant Vector := Project (V, F, Signed);
      B : constant Vector := Project (W, G, Signed);
   begin
      pragma Assert (for all J in Width => A (J) = B (J));
      pragma Assert (A = B);
      for I in reverse Width loop
         pragma Loop_Invariant (Raw (A, I) = Raw (B, I));
      end loop;
      pragma Assert (Value (A, Signed) = Value (B, Signed));
   end Same_Value;
end Scalars;
