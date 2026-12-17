with Ada.Command_Line;
with Ada.Text_IO;
with Bench_Timing; use Bench_Timing;
with Fast_Strings; use Fast_Strings;

procedure Bench_Text is
   type Workload is
     (Plain,
      Multibyte,
      Bad_First,
      Bad_Late,
      Forward_Miss,
      Backward_Miss,
      Forward_First,
      Backward_Last,
      Forward_Filter,
      Backward_Filter);

   N    : constant := 4096;
   Four : constant String :=
     [Character'Val (16#F0#),
      Character'Val (16#9F#),
      Character'Val (16#99#),
      Character'Val (16#82#)];

   procedure Measure (Kind : Workload) is
      Runs          : constant Positive :=
        (if Kind in Bad_First | Forward_First | Backward_Last
         then 1_000_000
         else 4_096);
      S             : String (1 .. N)
      with Alignment => 64;
      Pattern       : String (41 .. 46) := "aaaaab";
      From          : Positive
      with Volatile;
      Expected, Sum : Long_Long_Integer := 0;
      T             : Stopwatch;
      Elapsed_Time  : Duration;
   begin
      S := [others => 'a'];
      From := S'First;
      case Kind is
         when Plain                            =>
            Expected := 1;

         when Multibyte | Bad_First | Bad_Late =>
            for I in 0 .. N / 4 - 1 loop
               S (4 * I + 1 .. 4 * I + 4) := Four;
            end loop;
            case Kind is
               when Bad_First =>
                  S (1) := Character'Last;

               when Bad_Late  =>
                  S (N - 5) := ASCII.NUL;

               when others    =>
                  Expected := 1;
            end case;

         when Forward_Miss | Backward_Miss     =>
            null;

         when Forward_First                    =>
            S (1 .. Pattern'Length) := Pattern;
            Expected := 1;

         when Backward_Last                    =>
            S (N - 5 .. N) := Pattern;
            Expected := N - 5;

         when Forward_Filter | Backward_Filter =>
            --  Both the first byte and the replacement anchor occur
            --  frequently. The only full hit is beyond many rejections.
            Pattern := "there ";
            for I in 0 .. N / 16 - 1 loop
               S (I * 16 + 1 .. I * 16 + 16) := "the three trees ";
            end loop;
            declare
               Pos : constant Positive :=
                 (if Kind = Forward_Filter then N - 5 else 1);
            begin
               S (Pos .. Pos + 5) := Pattern;
               Expected := Long_Long_Integer (Pos);
            end;
      end case;

      --  A volatile slice bound keeps the pure calls inside the loop.
      T := Started;
      case Kind is
         when Plain .. Bad_Late                               =>
            for I in 1 .. Runs loop
               Sum := Sum + Boolean'Pos (Is_UTF8 (S (From .. N)));
            end loop;

         when Forward_Miss | Forward_First | Forward_Filter   =>
            for I in 1 .. Runs loop
               Sum := Sum + Long_Long_Integer (Find (S (From .. N), Pattern));
            end loop;

         when Backward_Miss | Backward_Last | Backward_Filter =>
            for I in 1 .. Runs loop
               Sum :=
                 Sum
                 + Long_Long_Integer (Reverse_Find (S (From .. N), Pattern));
            end loop;
      end case;
      Elapsed_Time := Elapsed (T);
      if Sum /= Expected * Long_Long_Integer (Runs) then
         raise Program_Error with Kind'Image;
      end if;
      Ada.Text_IO.Put_Line
        (Kind'Image
         & Long_Float'Image
             (Long_Float (Elapsed_Time) * 1.0E9 / Long_Float (Runs)));
   end Measure;
begin
   if Ada.Command_Line.Argument (1) = "utf8" then
      for Kind in Plain .. Bad_Late loop
         Measure (Kind);
      end loop;
   else
      for Kind in Forward_Miss .. Backward_Filter loop
         Measure (Kind);
      end loop;
   end if;
end Bench_Text;
