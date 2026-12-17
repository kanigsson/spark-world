package body Searches
  with SPARK_Mode
is
   function First (S : String; X : Character) return Natural is
   begin
      for I in S'Range loop
         if S (I) = X then
            return I;
         end if;
         pragma Loop_Invariant (for all K in S'First .. I => S (K) /= X);
      end loop;
      return 0;
   end First;

   function Last (S : String; X : Character) return Natural is
   begin
      for I in reverse S'Range loop
         if S (I) = X then
            return I;
         end if;
         pragma Loop_Invariant (for all K in I .. S'Last => S (K) /= X);
      end loop;
      return 0;
   end Last;
end Searches;
