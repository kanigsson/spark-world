with Ada.Text_IO;  use Ada.Text_IO;
with Interfaces;   use Interfaces;
with Kernels;      use Kernels;
with Bench_Timing; use Bench_Timing;

procedure Bench_Kernels is
   Text  : constant String (1 .. 4096) := [others => 'a'];
   Other : String (1 .. 128) := [others => 'a'];
   Sum   : Natural;
   Start : Stopwatch;

   procedure Finish (Name : String; Runs, Expected : Positive) is
      Time : constant Duration := Elapsed (Start);
   begin
      if Sum /= Runs * Expected then
         raise Program_Error;
      end if;
      Put_Line
        (Name
         & " "
         & Long_Float'Image (Long_Float (Time) * 1.0E9 / Long_Float (Runs)));
      Sum := 0;
   end Finish;
begin
   for I in 1 .. 32 loop
      Other (4 * I) := 'b';
   end loop;
   Sum := 0;
   Start := Started;
   for I in 1 .. 2500 loop
      Sum := Sum + Distance (Text (1 .. 128), Other);
   end loop;
   Finish ("Distance", 2500, 32);

   Start := Started;
   for I in 1 .. 30000 loop
      Sum := Sum + LCP (Text, 1, 2);
   end loop;
   Finish ("LCP", 30000, 4095);

   Start := Started;
   for I in 1 .. 1_000_000 loop
      Sum := Sum + Places (Unsigned_64'Last - Unsigned_64 (I));
   end loop;
   Finish ("Places", 1_000_000, 20);
end Bench_Kernels;
