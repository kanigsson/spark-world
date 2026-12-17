with Ada.Command_Line;
with Ada.Text_IO;
with Bench_Timing; use Bench_Timing;
with Fast_Strings; use Fast_Strings;

procedure Bench_Guidance is
   type Workload is (Short, Long, Miss, First, Reject, Candidate);
   Pattern : constant String (41 .. 45) := "xyzzy";

   procedure Check_Probe (Low : Positive) is
      S : String (Low .. Low + 132);
   begin
      for I in Low + 1 .. Low + 128 loop
         S := [others => '.'];
         if Probe_Test (S, Pattern, Low + 1) then
            raise Program_Error;
         end if;
         --  Both implementations test exactly three bytes. A candidate
         --  may be a false positive, which the caller has to check.
         S (I .. I + 4) := "x.z.y";
         if not Probe_Test (S, Pattern, Low + 1) then
            raise Program_Error;
         end if;
         S (I .. I + 4) := Pattern;
         if not Probe_Test (S, Pattern, Low + 1) then
            raise Program_Error;
         end if;
      end loop;
   end Check_Probe;

   procedure Measure (Kind : Workload) is
      N             : constant Positive :=
        (case Kind is
           when Short              => 16,
           when Long               => 1_048_576,
           when First | Miss       => 4096,
           when Reject | Candidate => 132);
      Runs          : constant Positive :=
        (if Kind in Short | First | Reject | Candidate
         then 2_000_000
         else 134_217_728 / N);
      S             : String (1 .. N)
      with Alignment => 64;
      Item          : Character
      with Volatile;
      From          : Positive
      with Volatile;
      Expected, Sum : Natural := 0;
      T             : Stopwatch;
      Elapsed_Time  : Duration;
   begin
      Item := 'x';
      From := 1;
      S := [others => '.'];
      case Kind is
         when Short | Long  =>
            for I in 1 .. N / 8 loop
               S (8 * I) := Item;
            end loop;
            Expected := N / 8;

         when First         =>
            S (1) := Item;
            Expected := 1;

         when Candidate     =>
            S (1 .. 5) := Pattern;
            Expected := 1;

         when Miss | Reject =>
            null;
      end case;
      T := Started;
      case Kind is
         when Short | Long       =>
            for I in 1 .. Runs loop
               Sum := Sum + Count (S, Item);
            end loop;

         when First | Miss       =>
            for I in 1 .. Runs loop
               Sum := Sum + Find (S, Item);
            end loop;

         when Reject | Candidate =>
            for I in 1 .. Runs loop
               Sum := Sum + Boolean'Pos (Probe_Test (S, Pattern, From));
            end loop;
      end case;
      Elapsed_Time := Elapsed (T);
      if Sum /= Expected * Runs then
         raise Program_Error;
      end if;
      Ada.Text_IO.Put_Line
        (Kind'Image
         & Long_Float'Image
             (Long_Float (Elapsed_Time) * 1.0E9 / Long_Float (Runs)));
   end Measure;
begin
   if Ada.Command_Line.Argument (1) = "count" then
      Measure (Long);
      Measure (Short);
   elsif Ada.Command_Line.Argument (1) = "find" then
      Measure (Miss);
      Measure (First);
   else
      Check_Probe (1);
      Check_Probe (Positive'Last - 132);
      Measure (Reject);
      Measure (Candidate);
   end if;
end Bench_Guidance;
