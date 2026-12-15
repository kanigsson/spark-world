with Ada.Text_IO;  use Ada.Text_IO;
with Bench_Timing; use Bench_Timing;
with Fast_Strings; use Fast_Strings;
with Interfaces.C; use Interfaces.C;
with System;

procedure String_Bench is

   function C_Find
     (S : System.Address; N : int; Item : unsigned_char) return int
   with Import, Convention => C;
   function C_Count
     (S : System.Address; N : int; Item : unsigned_char) return int
   with Import, Convention => C;
   procedure C_Replace (S : System.Address; N : int; From, To : unsigned_char)
   with Import, Convention => C;

   X : constant unsigned_char := Character'Pos ('x');
   Y : constant unsigned_char := Character'Pos ('y');

   type Operation is (Miss, Hit_First, Hit_Last, Frequency, Rewrite);
   package Times is new Float_IO (Long_Float);

   -------------
   -- Measure --
   -------------

   procedure Measure (N : Positive; Op : Operation; Use_C : Boolean) is
      --  Use an odd number of replacements so a no-op fails validation
      Runs          : constant Positive :=
        (if Op = Hit_First then 2_000_000 else 2 * (16_777_216 / N) + 1);
      S             : String (1 .. N)
      with Alignment => 64;
      --  Prevent hoisting a pure call on an invariant string
      Item          : Character
      with Volatile;
      Expected, Sum : Natural := 0;
      Start         : Stopwatch;
      Best          : Duration := Duration'Last;
   begin
      S := [others => 'a'];
      Item := 'x';
      case Op is
         when Miss                =>
            null;

         when Hit_First           =>
            S (1) := 'x';
            Expected := 1;

         when Hit_Last            =>
            S (N) := 'x';
            Expected := N;

         when Frequency | Rewrite =>
            for I in 1 .. N / 8 loop
               S (8 * I) := 'x';
            end loop;
            Expected := N / 8;
      end case;
      for Trial in 1 .. 3 loop
         Sum := 0;
         Start := Started;
         case Op is
            when Miss | Hit_First | Hit_Last =>
               for I in 1 .. Runs loop
                  Sum :=
                    Sum
                    + (if Use_C
                       then
                         Natural
                           (C_Find (S'Address, int (N), Character'Pos (Item)))
                       else Find (S, Item));
               end loop;

            when Frequency                   =>
               for I in 1 .. Runs loop
                  Sum :=
                    Sum
                    + (if Use_C
                       then
                         Natural
                           (C_Count (S'Address, int (N), Character'Pos (Item)))
                       else Fast_Strings.Count (S, Item));
               end loop;

            when Rewrite                     =>
               for I in 1 .. Runs / 2 loop
                  if Use_C then
                     C_Replace (S'Address, int (N), X, Y);
                     C_Replace (S'Address, int (N), Y, X);
                  else
                     Replace (S, 'x', 'y');
                     Replace (S, 'y', 'x');
                  end if;
               end loop;
               if Use_C then
                  C_Replace (S'Address, int (N), X, Y);
               else
                  Replace (S, 'x', 'y');
               end if;
         end case;
         Best := Duration'Min (Best, Elapsed (Start));
         if Op = Rewrite then
            for I in S'Range loop
               if S (I) /= (if I mod 8 = 0 then 'y' else 'a') then
                  raise Program_Error;
               end if;
            end loop;
            Replace (S, 'y', 'x');
         elsif Sum /= Runs * Expected then
            raise Program_Error;
         end if;
      end loop;
      Times.Put
        (Long_Float (Best) * 1.0E9 / Long_Float (Runs),
         Fore => 8,
         Aft  => 2,
         Exp  => 0);
   end Measure;

   Sizes : constant array (Positive range <>) of Positive :=
     [16, 256, 4096, 1_048_576];
begin
   Put_Line (" bytes   operation     SPARK ns       C ns");
   for N of Sizes loop
      for Op in Operation loop
         Put
           (N'Image
            & (1 .. 9 - N'Image'Length => ' ')
            & Op'Image
            & (1 .. 11 - Op'Image'Length => ' '));
         Measure (N, Op, False);
         Measure (N, Op, True);
         New_Line;
      end loop;
   end loop;
end String_Bench;
