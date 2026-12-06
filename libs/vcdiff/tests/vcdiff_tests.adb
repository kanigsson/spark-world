with Suffixes.Arrays;
with VCDIFF;      use VCDIFF;
with Test_Checks; use Test_Checks;

procedure VCDIFF_Tests is
   type Numbers is array (Positive range <>) of Natural;
   function Bytes (V : Numbers) return String is
      R : String (V'Range);
   begin
      for I in V'Range loop
         R (I) := Character'Val (V (I));
      end loop;
      return R;
   end Bytes;

   procedure Round_Trip (Old, Data : String) is
      Buffer   : String (3 .. Size_Bound (Data'Length) + 2);
      Restored : String (7 .. 6 + Data'Length) := [others => '?'];
      First    : Positive;
      Used     : Natural;
      Result   : Status;
   begin
      Make_Patch (Old, Data, Buffer, First);
      Apply (Old, Buffer (First .. Buffer'Last), Restored, Used, Result);
      Check
        (Result = Success and Used = Data'Length and Restored = Data,
         "round trip");
   end Round_Trip;

   procedure Decode (Old, Wire, Expected : String; Want : Status := Success) is
      Output : String (31 .. 30 + Expected'Length) := [others => '?'];
      Used   : Natural;
      Result : Status;
   begin
      Apply (Old, Wire, Output, Used, Result);
      Check
        (Result = Want
         and then (Result /= Success
                   or else (Used = Expected'Length and Output = Expected)),
         "wire decode " & Want'Image & " / " & Result'Image);
   end Decode;

   Seed : constant String := "0123456789abcdefghijklmnopqrstuvwxyz";
   ABC  : constant String :=
     Magic & Bytes ([0, 11, 9, 0, 3, 2, 1]) & "abc" & Bytes ([4, 22, 0]);
   --  Opcode 22 copies six bytes. First emit three bytes, then read at 0.
begin
   Start ("VCDIFF", Stop_On_Fail => True);
   Round_Trip ("", "");
   Round_Trip (Seed, "");
   Round_Trip ("", Seed);
   Round_Trip (Seed, Seed);
   Round_Trip (Seed, "!" & Seed & Seed & "?");
   Round_Trip (Seed, Seed (17 .. 36) & Seed (1 .. 16));
   for I in 0 .. 120 loop
      declare
         S : String (1 .. I);
      begin
         for J in S'Range loop
            S (J) := Character'Val ((J * 37 + I) mod 256);
         end loop;
         Round_Trip (S, S & S);
      end;
   end loop;
   Decode ("", ABC, "abcabcabc");
   Decode ("", ABC, "abc", Output_Too_Small);
   Decode ("", Magic & Bytes ([0, 8, 6, 0, 1, 2, 0, 120, 0, 6]), "xxxxxx");
   Decode
     ("", ABC & Bytes ([2, 3, 3, 8, 3, 0, 0, 2, 1, 19, 3, 0]), "abcabcabcabc");
   Decode
     ("",
      ABC & Bytes ([2, 3, 3, 8, 3, 0, 0, 2, 1, 19, 3, 0]),
      "abcabcabc",
      Output_Too_Small);
   Decode ("", Magic (1 .. 4) & Character'Val (2), "", Unsupported);
   Decode ("", Magic & Bytes ([3, 0]), "", Invalid_Patch);
   Decode ("", Magic & Bytes ([1, 2, 0, 5, 0, 0, 0, 0, 0]), "", Invalid_Patch);
   declare
      Periodic : String (1 .. 258);
   begin
      for I in Periodic'Range loop
         Periodic (I) := (if I mod 2 = 0 then 'a' else 'b');
      end loop;
      declare
         Source : String renames Periodic (1 .. 256);
         Index  : constant Suffixes.Arrays.Positions :=
           Suffixes.Arrays.Suffix_Array (Source);
      begin
         for Start in 2 .. 3 loop
            declare
               Revision : String renames Periodic (Start .. Start + 255);
               Patch    : String (1 .. Size_Bound (Revision'Length));
               Restored : String (1 .. Revision'Length);
               First    : Positive;
               Used     : Natural;
               Result   : Status;
            begin
               Make_Patch_Indexed (Source, Revision, Index, Patch, First);
               Check (Patch'Last - First + 1 < 64, "long periodic match");
               Apply
                 (Source, Patch (First .. Patch'Last), Restored, Used, Result);
               Check
                 (Result = Success
                  and Used = Revision'Length
                  and Restored = Revision,
                  "reuse one index for two non-one-based revisions");
            end;
         end loop;
      end;
   end;
   declare
      type Indices is new Suffixes.Arrays.Positions (1 .. Seed'Length);
      Bad_Order : constant Indices := [others => 1];
      P         : String (1 .. Size_Bound (Seed'Length));
      R         : String (1 .. Seed'Length);
      F         : Positive;
      U         : Natural;
      S         : Status;
   begin
      Make_Patch_Indexed
        (Seed, Seed, Suffixes.Arrays.Positions (Bad_Order), P, F);
      Apply (Seed, P (F .. P'Last), R, U, S);
      Check
        (S = Success and U = Seed'Length and R = Seed,
         "index quality affects only match choices");
   end;
   Decode
     ("", Magic & Bytes ([0, 7, 4, 0, 0, 1, 1, 20, 0]), "xxxx", Invalid_Patch);
   Decode
     ("",
      Magic & Bytes ([0, 8, 4, 0, 1, 2, 0, 120, 0, 3]),
      "xxxx",
      Invalid_Patch);
   for I in Magic'Length + 1 .. ABC'Last - 1 loop
      Decode ("", ABC (1 .. I), "abcabcabc", Invalid_Patch);
   end loop;
   Report;
end VCDIFF_Tests;
