package body Suffixes
  with SPARK_Mode
is
   function Count (S : String; From : Positive; X : Character) return Natural
   is
      Total : Natural := 0;
   begin
      for I in reverse From .. S'Last loop
         if S (I) = X then
            Total := Total + 1;
         end if;
         pragma Loop_Invariant (Total <= S'Last - I + 1);
         pragma Loop_Invariant (Total = Hits (S, I, X));
      end loop;
      return Total;
   end Count;

   function Find (S : String; From : Positive; X : Character) return Natural is
      Position : Natural := 0;
   begin
      for I in reverse From .. S'Last loop
         if S (I) = X then
            Position := I;
         end if;
         pragma Loop_Invariant (Is_First (S, I, X, Position));
      end loop;
      return Position;
   end Find;
end Suffixes;
