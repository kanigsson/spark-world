with Ada.Text_IO;
with Fast_Strings.Unicode.Round_Trips; use Fast_Strings.Unicode.Round_Trips;

--  Exercise the proof clients themselves in the contracts build.

procedure Round_Trip_Tests is
   procedure Both (S : String; T : Wide_String) with Ghost is
      Max   : constant Positive := Positive'Last;
      Bytes : String (Max - 95 .. Max) := (others => '!');
      Units : Wide_String (Max - 95 .. Max) := (others => '!');
      N     : Natural;
      OK    : Boolean;
   begin
      From_UTF8 (S, Units, Bytes, N, OK);
      pragma
        Assert
          (OK
             and then N = S'Length
             and then Bytes (Bytes'First .. Bytes'First - 1 + N) = S);
      From_UTF16 (T, Bytes, Units, N, OK);
      pragma
        Assert
          (OK
             and then N = T'Length
             and then Units (Units'First .. Units'First - 1 + N) = T);
   end Both;

   function Byte (N : Natural) return Character
   is (Character'Val (N));
   function Unit (N : Natural) return Wide_Character
   is (Wide_Character'Val (N));
   Max : constant Positive := Positive'Last;
   --  Include a real NUL, all UTF-8 widths and both ends of the
   --  supplementary range. Inputs and results have different origins.
   S   : constant String (Max - 13 .. Max) :=
     ASCII.NUL
     & Byte (194)
     & Byte (128)
     & Byte (224)
     & Byte (160)
     & Byte (128)
     & Byte (240)
     & Byte (144)
     & Byte (128)
     & Byte (128)
     & Byte (244)
     & Byte (143)
     & Byte (191)
     & Byte (191);
   T   : constant Wide_String (Max - 6 .. Max) :=
     (Unit (0),
      Unit (128),
      Unit (2048),
      Unit (16#D800#),
      Unit (16#DC00#),
      Unit (16#DBFF#),
      Unit (16#DFFF#));
begin
   Both ("", "");
   Both (S, T);
   Both ("abcdefgh" & S, "abcdefgh" & T);
   Ada.Text_IO.Put_Line ("Fast_Strings.Unicode round trips passed");
end Round_Trip_Tests;
