with Ore.Images; use Ore.Images;

package body Unified_Numbers
  with SPARK_Mode
is
   function Decimal (N : Offset) return String is
      Raw : constant String := Ore.Images.Decimal (N);
      S   : constant String (1 .. Raw'Length) := Raw;
      procedure Prove_Value with Ghost, Post => Value (S) = N is
      begin
         for I in S'Range loop
            declare
               Q : constant Natural := Decimal_Prefix (N, S'Last - I);
            begin
               pragma Assert (Q / 10 = Decimal_Prefix (N, S'Last - I + 1));
               pragma Assert (S (I) = Raw (Raw'First + (I - 1)));
               pragma
                 Assert
                   (Character'Pos (S (I)) - Character'Pos ('0') = Q mod 10);
            end;
            pragma
              Loop_Invariant
                (Value (S (1 .. I)) = Decimal_Prefix (N, S'Last - I));
         end loop;
      end Prove_Value;
   begin
      Prove_Value;
      return S;
   end Decimal;
end Unified_Numbers;
