package body Witnesses
  with SPARK_Mode
is
   function Maximum (A : Samples) return Integer is
      Best   : Integer := A (1);
      Winner : Positive := 1
      with Ghost;
   begin
      for I in A'Range loop
         if A (I) > Best then
            Best := A (I);
            Winner := I;
         end if;
         pragma Loop_Invariant (for all J in 1 .. I => A (J) <= Best);
         pragma Loop_Invariant (Winner <= I);
         pragma Loop_Invariant (A (Winner) = Best);
      end loop;
      return Best;
   end Maximum;

   function Has_Drop (A : Samples) return Boolean is
      Found : Boolean := False;
      Where : Positive := 1
      with Ghost;
   begin
      for I in 2 .. A'Last loop
         if A (I) < A (I - 1) then
            Found := True;
            Where := I;
         end if;
         pragma
           Loop_Invariant
             (if not Found then (for all J in 2 .. I => A (J) >= A (J - 1)));
         pragma Loop_Invariant (if Found then Where in 2 .. I);
         pragma Loop_Invariant (if Found then A (Where) < A (Where - 1));
      end loop;
      return Found;
   end Has_Drop;
end Witnesses;
