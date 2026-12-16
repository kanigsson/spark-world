with Ada.Command_Line;
with Ada.Text_IO; use Ada.Text_IO;
with Test_Checks; use Test_Checks;
with Bench_Timing;
with Windows;     use Windows;

procedure Check_Windows is
   procedure Verify (First : Positive) is
      S : String (First .. First + (Width + 3)) := (others => '.');
   begin
      for Offset in 0 .. 4 loop
         declare
            From : constant Positive := First + Offset;
         begin
            --  Put matches outside the window on both sides when possible.
            S := (others => 'x');
            S (From .. From + (Width - 1)) := (others => '.');
            Check (Find (S, From, 'x') = 0);
            for I in reverse 0 .. Width - 1 loop
               S (From + I) := 'x';
               Check (Find (S, From, 'x') = From + I);
               S (From + I) := '.';
            end loop;
            for I in reverse 0 .. Width - 1 loop
               S (From + I) := 'x';
               Check (Find (S, From, 'x') = From + I);
            end loop;
         end;
      end loop;
   end Verify;

   procedure Bench is
      Runs : constant := 1_000_000;
      S    : String (41 .. 41 + Width) := (others => '.');
      Sum  : Natural := 0;
      T    : Bench_Timing.Stopwatch;
   begin
      --  Alternate a last-byte hit and a miss.
      S (S'Last) := 'x';
      T := Bench_Timing.Started;
      for I in 1 .. Runs loop
         Sum := Sum + Find (S, S'First + I mod 2, 'x');
      end loop;
      declare
         Elapsed : constant Duration := Bench_Timing.Elapsed (T);
      begin
         if Sum /= S'Last * (Runs / 2) then
            raise Program_Error;
         end if;
         Put_Line
           ("Find "
            & Long_Float'Image
                (Long_Float (Elapsed) * 1.0E9 / Long_Float (Runs)));
      end;
   end Bench;
begin
   if Ada.Command_Line.Argument_Count > 0 then
      Bench;
      return;
   end if;
   Start ("windows");
   Verify (1);
   Verify (41);
   Verify (Positive'Last - (Width + 3));
   Report;
end Check_Windows;
