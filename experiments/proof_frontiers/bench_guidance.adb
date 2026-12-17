with Ada.Command_Line;
with Ada.Text_IO;
with Bench_Timing; use Bench_Timing;
with Fast_Strings; use Fast_Strings;

procedure Bench_Guidance is
   type Workload is
     (Short,
      Long,
      Miss,
      First,
      Reject,
      Candidate,
      Back_Miss,
      Back_Last,
      All_ASCII,
      Early,
      Late);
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

   procedure Check_Scans (Low : Positive) is
      type Positive_Array is array (Positive range <>) of Positive;
      S    : String (Low .. Low + 512);
      High : constant Character := Character'Val (128);
   begin
      if Prefix_Test ("") /= 0 or else Reverse_Find ("", High) /= 0 then
         raise Program_Error;
      end if;
      --  Cover both sides of the block boundary and the last legal index.
      for N of Positive_Array'(1, 255, 256, 257, 512, 513) loop
         declare
            T : String renames S (S'Last - (N - 1) .. S'Last);
         begin
            T := [others => ASCII.DEL];
            if Prefix_Test (T) /= N or else Reverse_Find (T, High) /= 0 then
               raise Program_Error;
            end if;
            for I in T'Range loop
               T (I) := High;
               if Prefix_Test (T) /= I - T'First
                 or else Reverse_Find (T, High) /= I
               then
                  raise Program_Error;
               end if;
               T (T'First) := High;
               if Prefix_Test (T) /= 0 or else Reverse_Find (T, High) /= I then
                  raise Program_Error;
               end if;
               T (T'First) := ASCII.DEL;
               T (I) := ASCII.DEL;
            end loop;
         end;
      end loop;
   end Check_Scans;

   procedure Measure (Kind : Workload) is
      N             : constant Positive :=
        (case Kind is
           when Short
           => 16,
           when Long
           => 1_048_576,
           when First | Miss | Back_Miss | Back_Last | All_ASCII | Early | Late
           => 4096,
           when Reject | Candidate
           => 132);
      Runs          : constant Positive :=
        (if Kind in Short | First | Reject | Candidate | Back_Last | Early
         then 2_000_000
         else 134_217_728 / N);
      S             : String (1 .. N)
      with Alignment => 64;
      Item          : Character
      with Volatile;
      From          : Positive
      with Volatile;
      Expected, Sum : Long_Long_Integer := 0;
      T             : Stopwatch;
      Elapsed_Time  : Duration;
   begin
      Item := 'x';
      From := 1;
      S := [others => '.'];
      case Kind is
         when Short | Long              =>
            for I in 1 .. N / 8 loop
               S (8 * I) := Item;
            end loop;
            Expected := Long_Long_Integer (N / 8);

         when First                     =>
            S (1) := Item;
            Expected := 1;

         when Candidate                 =>
            S (1 .. 5) := Pattern;
            Expected := 1;

         when Back_Last                 =>
            S (N) := Item;
            Expected := Long_Long_Integer (N);

         when All_ASCII                 =>
            Expected := Long_Long_Integer (N);

         when Early                     =>
            S (1) := Character'Last;

         when Late                      =>
            S (N) := Character'Last;
            Expected := Long_Long_Integer (N - 1);

         when Miss | Reject | Back_Miss =>
            null;
      end case;
      T := Started;
      case Kind is
         when Short | Long             =>
            for I in 1 .. Runs loop
               Sum := Sum + Long_Long_Integer (Count (S, Item));
            end loop;

         when First | Miss             =>
            for I in 1 .. Runs loop
               Sum := Sum + Long_Long_Integer (Find (S, Item));
            end loop;

         when Back_Miss | Back_Last    =>
            for I in 1 .. Runs loop
               Sum := Sum + Long_Long_Integer (Reverse_Find (S, Item));
            end loop;

         when All_ASCII | Early | Late =>
            for I in 1 .. Runs loop
               --  Read a volatile bound to prevent hoisting the pure call.
               Sum := Sum + Long_Long_Integer (Prefix_Test (S (From .. N)));
            end loop;

         when Reject | Candidate       =>
            for I in 1 .. Runs loop
               Sum := Sum + Boolean'Pos (Probe_Test (S, Pattern, From));
            end loop;
      end case;
      Elapsed_Time := Elapsed (T);
      if Sum /= Expected * Long_Long_Integer (Runs) then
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
   elsif Ada.Command_Line.Argument (1) = "reverse" then
      Check_Scans (41);
      Check_Scans (Positive'Last - 512);
      Measure (Back_Miss);
      Measure (Back_Last);
   elsif Ada.Command_Line.Argument (1) = "ascii" then
      Check_Scans (41);
      Check_Scans (Positive'Last - 512);
      Measure (All_ASCII);
      Measure (Early);
      Measure (Late);
   else
      Check_Probe (1);
      Check_Probe (Positive'Last - 132);
      Measure (Reject);
      Measure (Candidate);
   end if;
end Bench_Guidance;
