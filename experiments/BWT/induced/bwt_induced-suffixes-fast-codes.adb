with BWT.Permutations;

package body BWT_Induced.Suffixes.Fast.Codes
  with SPARK_Mode
is
   procedure Compare_Keys (Rank : Slots; A, B, Span : Positive) is
   begin
      null;
   end Compare_Keys;

   procedure Run_Order (S : Sequence; I, J : Positive) is
   begin
      if I < J then
         Run_Order (S, I + 1, J);
      end if;
   end Run_Order;

   procedure Relate (S : Sequence; I, J : Positive) is
   begin
      if I <= J then
         Run_Order (S, I, J);
      else
         Run_Order (S, J, I);
      end if;
   end Relate;

   function Inverse (A : Slots) return Positions is
      M : constant Positions := [for I in A'Range => A (I)];
   begin
      return BWT.Permutations.Inverse (M);
   end Inverse;
end BWT_Induced.Suffixes.Fast.Codes;
