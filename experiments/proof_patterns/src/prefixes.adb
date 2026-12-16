package body Prefixes
  with SPARK_Mode
is
   function Resume (S : String; Done, Saved : Natural) return Natural is
      Total : Natural := Saved;
   begin
      for I in 1 .. S'Length - Done loop
         if S (Done + I) = '1' then
            Total := Total + 1;
         end if;
         pragma Loop_Invariant (Total <= Done + I);
         pragma Loop_Invariant (Total = Rank (S, Done + I));
      end loop;
      return Total;
   end Resume;

   function Maximum (S : Samples) return Natural is
      Best : Natural := 0;
   begin
      for I in S'Range loop
         if S (I) > Best then
            Best := S (I);
         end if;
         pragma Loop_Invariant (Best >= S (I));
         pragma Loop_Invariant (Best = Peak (S, I));
      end loop;
      return Best;
   end Maximum;
end Prefixes;
