with Ore.Decimals; use Ore.Decimals;
with Ore.Images;   use Ore.Images;

procedure Decimal_Round_Trip (N, Limit : Natural)
with
  SPARK_Mode,
  Ghost => Static,
  Pre   => N <= Limit,
  Post  => Read (Decimal (N), Limit) = (Ok, N)
is
   S : constant String := Decimal (N);
begin
   for I in S'Range loop
      declare
         Q : constant Natural := Decimal_Prefix (N, S'Last - I);
      begin
         pragma Assert (Q / 10 = Decimal_Prefix (N, S'Last - I + 1));
         pragma
           Assert (Character'Pos (S (I)) - Character'Pos ('0') = Q mod 10);
      end;
      pragma
        Loop_Invariant
          (Prefix (S (S'First .. I), Limit) = Decimal_Prefix (N, S'Last - I));
   end loop;
end Decimal_Round_Trip;
