with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with Benchmark_Calls;  use Benchmark_Calls;
with Bench_Timing;     use Bench_Timing;

procedure Bench_Patterns is
   Measuring_Compile : constant Boolean := Argument (4) = "compile";
   Runs              : Positive := 1;
   Start             : Stopwatch;
   Total             : Duration;
begin
   Initialize;
   if Argument (4) = "check" then
      Check;
      return;
   end if;
   if Measuring_Compile then
      Compile;
   else
      Install;
      Search;
   end if;
   loop
      Start := Started;
      if Measuring_Compile then
         for I in 1 .. Runs loop
            Compile;
         end loop;
      else
         for I in 1 .. Runs loop
            Search;
         end loop;
      end if;
      Total := Elapsed (Start);
      exit when Total >= Duration'Value (Argument (5));
      Runs := 2 * Runs;
   end loop;
   Put_Line
     (Records'Image & Bytes'Image & Hits'Image & Runs'Image & Total'Image);
end Bench_Patterns;
