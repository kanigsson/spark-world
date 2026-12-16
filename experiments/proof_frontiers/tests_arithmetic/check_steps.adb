with Ada.Command_Line;
with Ada.Text_IO; use Ada.Text_IO;
with Test_Checks; use Test_Checks;
with Bench_Timing;
with Steps;       use Steps;

procedure Check_Steps is
   use type Word;

   procedure Verify (V : Word) is
      Q     : Word := V;
      Count : Positive := 1;
   begin
      while Q >= Radix loop
         Q := Q / Radix;
         Count := Count + 1;
      end loop;
      Check (Places (V) = Count);
      Q := V;
      for N in 0 .. Pairs loop
         Check (Scale (V, N) = Q);
         Q := Q * Radix * Radix;
      end loop;
   end Verify;

   procedure Bench is
      Runs  : constant := 1_000_000;
      Start : Bench_Timing.Stopwatch;
      Sum   : Natural := 0;
      Total : Word := 0;
      procedure Finish (Name : String) is
         Time : constant Duration := Bench_Timing.Elapsed (Start);
      begin
         Put_Line
           (Name
            & " "
            & Long_Float'Image
                (Long_Float (Time) * 1.0E9 / Long_Float (Runs)));
      end Finish;
   begin
      Start := Bench_Timing.Started;
      for I in 1 .. Runs loop
         Sum := Sum + Places (Word'Last - Word (I));
      end loop;
      Finish ("Places");
      if Sum /= Runs * Places (Word'Last) then
         raise Program_Error;
      end if;
      Start := Bench_Timing.Started;
      for I in 1 .. Runs loop
         Total := Total + Scale (Word'Last - Word (I), Pairs - 1);
      end loop;
      Finish ("Scale");
      if Total
        /= Scale
             (Word'Last * Runs - Word'Mod (Runs * (Runs + 1) / 2), Pairs - 1)
      then
         raise Program_Error;
      end if;
   end Bench;

   Power : Word := 1;
begin
   if Ada.Command_Line.Argument_Count > 0 then
      Bench;
      return;
   end if;
   Start ("arithmetic");
   Verify (Word'Last);
   loop
      Verify (Power - 1);
      Verify (Power);
      Verify (Power + 1);
      exit when Power > Word'Last / Radix;
      Power := Power * Radix;
   end loop;
   for I in 0 .. 4095 loop
      Verify (Word (I));
      Verify (Word'Last - Word (I));
   end loop;
   Report;
end Check_Steps;
