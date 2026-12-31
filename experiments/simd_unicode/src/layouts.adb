with Interfaces; use Interfaces;

package body Layouts
  with SPARK_Mode
is

   function Build return Decoder is
      Power  : constant array (0 .. 12) of Positive range 1 .. 4096 :=
        (1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096);
      Result : Decoder :=
        (Lookup => (others => (0, 6)),
         Gather => (others => (others => 16#FF#)));
   begin
      --  Enumerate 4**3, 3**4 and 2**6 width combinations, with the
      --  narrower paths taking precedence. Replicate each prefix over
      --  every possible suffix of the 12-bit key.
      for Id in reverse Pattern loop
         declare
            Radix   : constant Positive :=
              (if Id < 64 then 2 elsif Id < 145 then 3 else 4);
            Lanes   : constant Positive := 12 / Radix;
            Stride  : constant Positive := (if Id < 64 then 2 else 4);
            Code    : Natural :=
              (if Id < 64 then Id elsif Id < 145 then Id - 64 else Id - 145);
            N, Ends : Natural := 0;
         begin
            for Lane in 0 .. Lanes - 1 loop
               pragma Loop_Invariant (N in Lane .. Lane * Radix);
               pragma Loop_Invariant (Ends <= Lane * 4096);
               declare
                  Width : constant Positive := 1 + Code mod Radix;
               begin
                  for J in 0 .. Width - 1 loop
                     Result.Gather (Id) (Lane * Stride + J) :=
                       Unsigned_8 (N + Width - 1 - J);
                  end loop;
                  N := N + Width;
                  Ends := Ends + Power (N - 1);
                  Code := Code / Radix;
               end;
            end loop;
            while Ends <= Key'Last loop
               pragma Loop_Variant (Increases => Ends);
               Result.Lookup (Ends) := (Id, N);
               Ends := Ends + Power (N);
            end loop;
         end;
      end loop;
      return Result;
   end Build;

   --  Pairs have one bit per word (needs a second byte). Triples
   --  have two (needs a second, needs a third), for four words.
   function Build (Pairs : Boolean) return Encoder is
      Result : Encoder :=
        (Scatter => (others => (others => 16#FF#)), Extra => (others => 0));
      Lanes  : constant Positive := (if Pairs then 8 else 4);
      Stride : constant Positive := 16 / Lanes;
   begin
      for K in Pack_Key loop
         declare
            N    : Natural := 0;
            Code : Natural := K;
         begin
            for Lane in 0 .. Lanes - 1 loop
               pragma
                 Loop_Invariant (N in Lane .. (if Pairs then 2 else 3) * Lane);
               declare
                  Width : constant Positive :=
                    (if Pairs
                     then 1 + Code mod 2
                     elsif Code mod 4 >= 2
                     then 3
                     else 1 + Code mod 2);
               begin
                  for J in 0 .. Width - 1 loop
                     Result.Scatter (K) (N + J) :=
                       Unsigned_8 (Lane * Stride + Width - 1 - J);
                  end loop;
                  N := N + Width;
                  Code := Code / (if Pairs then 2 else 4);
               end;
            end loop;
            Result.Extra (K) := N - Lanes;
         end;
      end loop;
      return Result;
   end Build;
end Layouts;
