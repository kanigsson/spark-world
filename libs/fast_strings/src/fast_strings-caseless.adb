package body Fast_Strings.Caseless
  with SPARK_Mode
is
   function Compare (Left, Right : String) return Ordering is
   begin
      for K in 0 .. Natural'Min (Left'Length, Right'Length) - 1 loop
         pragma Loop_Invariant (Static => Matching_Prefix (Left, Right, K));
         declare
            A : constant Character := Lower (Left (Left'First + K));
            B : constant Character := Lower (Right (Right'First + K));
         begin
            if A /= B then
               return (if A < B then Less else Greater);
            end if;
         end;
      end loop;
      return
        (if Left'Length < Right'Length
         then Less
         elsif Left'Length > Right'Length
         then Greater
         else Same);
   end Compare;

   function Hash (S : String) return Hash_Code is
      H : Hash_Code := 16#811C9DC5#;
   begin
      for K in 0 .. S'Length - 1 loop
         H := (H xor Character'Pos (Lower (S (S'First + K)))) * 16#01000193#;
         pragma Loop_Invariant (Static => H = Prefix_Hash (S, K + 1));
      end loop;
      return H;
   end Hash;

   procedure Equal_Hashes (Left, Right : String) is
   begin
      for K in 0 .. Left'Length - 1 loop
         pragma
           Assert
             (Lower (Left (Left'First + K)) = Lower (Right (Right'First + K)));
         pragma
           Loop_Invariant
             (Prefix_Hash (Left, K + 1) = Prefix_Hash (Right, K + 1));
      end loop;
   end Equal_Hashes;
end Fast_Strings.Caseless;
