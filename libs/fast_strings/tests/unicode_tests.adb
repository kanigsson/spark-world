with Ada.Command_Line;
with Decodes;
with FS_Codecs.Portable;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Fast_Strings;         use Fast_Strings;
with Fast_Strings.Unicode; use Fast_Strings.Unicode;
with Test_Checks;          use Test_Checks;
with Interfaces;           use Interfaces;

procedure Unicode_Tests is
   --  Executable proof invariants repeatedly traverse entire prefixes.
   --  Partition the expensive calls, keeping the same deterministic
   --  generator and inputs in every process. No arguments runs all cases.
   use Ada.Command_Line;
   Workers     : constant Positive :=
     (if Argument_Count = 0 then 1 else Positive'Value (Argument (1)));
   Worker      : constant Positive range 1 .. Workers :=
     (if Argument_Count = 0 then 1 else Positive'Value (Argument (2)));
   Case_Number : Natural := 0;
   function Selected return Boolean is
   begin
      Case_Number := Case_Number mod Workers + 1;
      return Case_Number = Worker;
   end Selected;

   function Byte (N : Natural) return Character
   is (Character'Val (N));
   function Word (N : Natural) return Wide_Character
   is (Wide_Character'Val (N));
   procedure Exercise (S : String; Expected : Wide_String) is
      T  : Wide_String (Positive'Last - (S'Length - 1) .. Positive'Last);
      R  : String (13 .. 12 + 3 * Expected'Length);
      N  : Natural;
      OK : Boolean;
   begin
      if not Selected then
         return;
      end if;
      Check (Is_UTF8 (S), "valid UTF-8 length" & S'Length'Image);
      To_UTF16 (S, T, N, OK);
      Check
        (OK
         and then N = Expected'Length
         and then T (T'First .. T'First + (N - 1)) = Expected,
         "decode" & S'Length'Image);
      To_UTF8 (Expected, R, N, OK);
      Check
        (OK and then N = S'Length and then R (13 .. 12 + N) = S,
         "encode" & S'Length'Image);
   end Exercise;

   --  Compare against GNAT's UTF-8 encoder and independently construct
   --  the expected UTF-16 units, including every supplementary scalar.
   procedure Scalars (Input : Wide_Wide_String) is
      S        : constant String :=
        Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Input);
      Expected : Wide_String (1 .. 2 * Input'Length);
      N, V     : Natural := 0;
   begin
      for C of Input loop
         V := Wide_Wide_Character'Pos (C);
         if V < 65536 then
            N := N + 1;
            Expected (N) := Word (V);
         else
            Expected (N + 1) := Word (16#D800# + (V - 65536) / 1024);
            Expected (N + 2) := Word (16#DC00# + V mod 1024);
            N := N + 2;
         end if;
      end loop;
      Exercise (S, Expected (1 .. N));
   end Scalars;

   procedure Compare (S : String) is
      T     : Wide_String (7 .. 6 + S'Length);
      N     : Natural;
      OK    : Boolean;
      Valid : constant Boolean := Decodes (S);
   begin
      if not Selected then
         return;
      end if;
      Check (FS_Codecs.Portable.Is_UTF8 (S) = Valid, "portable validator");
      Check (Is_UTF8 (S) = Valid, "validation" & S'Length'Image);
      To_UTF16 (S, T, N, OK);
      Check (OK = Valid and (Valid or N = 0), "decode status");
   end Compare;

   procedure Reject (S : Wide_String) is
      R  : String (1 .. 3 * S'Length);
      N  : Natural;
      OK : Boolean;
   begin
      if not Selected then
         return;
      end if;
      To_UTF8 (S, R, N, OK);
      Check (not OK and N = 0, "unpaired surrogate");
   end Reject;

   State  : Unsigned_32 := 123;
   function Random return Natural is
   begin
      State := 1664525 * State + 1013904223;
      return Natural (Shift_Right (State, 8));
   end Random;
   Block  : Wide_Wide_String (1 .. 257);
   N, V   : Natural := 0;
   Sample : String (1 .. 133);
   Widths : constant array (0 .. 3) of Natural :=
     (65, 16#6C1#, 16#5B57#, 16#10400#);
   Max    : constant Positive := Positive'Last;
   Empty  : Wide_String (1 .. 0);
   OK     : Boolean;
begin
   Start ("Fast_Strings.Unicode", Stop_On_Fail => True);
   if Worker = 1 then
      Check (Is_UTF8 (""), "empty input");
      --  Each byte must contribute to the high-bit test, even in the
      --  last vector of a prefix ending at the largest legal index.
      declare
         S : String (Max - 255 .. Max) := (others => ASCII.DEL);
      begin
         for I in S'Range loop
            S (I) := Byte (128);
            Check (not Is_UTF8 (S), "stray continuation in ASCII prefix");
            S (I) := ASCII.DEL;
         end loop;
      end;
      --  A real NUL and the sentinel must both reject a pending continuation.
      --  Exercise the ASCII shortcut after a register ending in a partial
      --  sequence, including a slice whose upper bound cannot be incremented.
      declare
         S    : String (Max - 383 .. Max) := (others => ASCII.NUL);
         Last : constant Positive := Max - 64;
      begin
         Check (Is_UTF8 (S), "embedded NULs");
         S (Last - 2 .. Last) := Byte (16#F4#) & Byte (16#8F#) & Byte (16#BF#);
         Check
           (not Is_UTF8 (S (S'First .. Last)), "missing final continuation");
         Check (not Is_UTF8 (S), "pending continuation before ASCII block");
         S (Last + 1) := Byte (16#BF#);
         Check (Is_UTF8 (S), "U+10FFFF across block boundary");
         S (Last - 1) := Byte (16#90#);
         Check (not Is_UTF8 (S), "above U+10FFFF across block boundary");
      end;
      To_UTF16 ("", Empty, N, OK);
      Check (OK and N = 0);
      To_UTF8 (Empty, Sample, N, OK);
      Check (OK and N = 0);
   end if;
   --  GNAT rejects these two noncharacters even though both are scalars.
   Exercise
     (Byte (239)
      & Byte (191)
      & Byte (190)
      & Byte (239)
      & Byte (191)
      & Byte (191),
      Word (65534) & Word (65535));
   for C in 0 .. 16#10FFFF# loop
      if C not in 16#D800# .. 16#DFFF# | 65534 .. 65535 then
         N := N + 1;
         Block (N) := Wide_Wide_Character'Val (C);
         if N = Block'Length then
            Scalars (Block);
            N := 0;
         end if;
      end if;
   end loop;
   Scalars (Block (1 .. N));

   --  Every sequence of eight widths, including all packing patterns.
   for Pattern in 0 .. 65535 loop
      V := Pattern;
      for J in 1 .. 8 loop
         Block (J) := Wide_Wide_Character'Val (Widths (V mod 4) + J);
         V := V / 4;
      end loop;
      Scalars (Block (1 .. 8));
      Compare (Byte (Pattern / 256) & Byte (Pattern mod 256));
   end loop;
   --  Exercise the long ASCII path and both sides of its boundary.
   for I in 254 .. 515 loop
      declare
         S : constant String (1 .. I) := (others => ASCII.DEL);
         T : constant Wide_String (1 .. I) := (others => Word (127));
      begin
         Exercise (S, T);
         Exercise (S & Byte (194) & Byte (128), T & Word (128));
         Compare (S & Byte (240) & Byte (144) & Byte (128));
         Reject (T & Word (16#D800#));
      end;
   end loop;
   for I in 0 .. 129 loop
      declare
         Prefix : constant String (1 .. I) := (others => 'a');
         W      : constant Wide_String (1 .. I) := (others => 'a');
         S      : constant String (Max - I - 3 .. Max) :=
           Prefix & Byte (240) & Byte (144) & Byte (128) & Byte (128);
         T      : constant Wide_String (Max - I - 1 .. Max) :=
           W & Word (16#D800#) & Word (16#DC00#);
      begin
         Exercise (S, T);
         for J in 1 .. 3 loop
            Compare (S (S'First .. Max - J));
         end loop;
         Reject (W & Word (16#D800#));
         Reject (W & Word (16#DC00#) & W);
         Reject (W & Word (16#DBFF#) & 'b' & W);
         for Lead in 192 .. 255 loop
            for Second in 128 .. 191 loop
               Sample := (others => 'x');
               N := I + 1;
               Sample (N) := Byte (Lead);
               Sample (N + 1) := Byte (Second);
               if Lead >= 224 then
                  Sample (N + 2) := Byte (128);
               end if;
               if Lead >= 240 then
                  Sample (N + 3) := Byte (128);
               end if;
               Compare (Sample);
            end loop;
         end loop;
      end;
   end loop;
   for I in 1 .. 10000 loop
      N := 1 + Random mod Block'Length;
      for C of Block (1 .. N) loop
         V := Random mod 4;
         V :=
           Random
           mod (case V is
                  when 0      => 128,
                  when 1      => 2048,
                  when 2      => 65536,
                  when others => 16#110000#);
         C :=
           Wide_Wide_Character'Val
             (if V in 16#D800# .. 16#DFFF# | 65534 .. 65535 then 0 else V);
      end loop;
      Scalars (Block (1 .. N));
      declare
         S : String :=
           Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Block (1 .. N));
      begin
         V := 1 + Random mod S'Length;
         S (V) := Byte (Random mod 256);
         Compare (S);
      end;
   end loop;
   --  Eight pairs and seven pairs followed by a triple have the
   --  same end mask. Exercise the last lead on either side of U+0800.
   declare
      S : String (Max - 16 .. Max);
      W : constant Wide_String (1 .. 7) := (others => Word (16#7FF#));
   begin
      for J in 0 .. 6 loop
         S (S'First + J * 2 .. S'First + J * 2 + 1) :=
           Byte (16#DF#) & Byte (16#BF#);
      end loop;
      S (Max - 2 .. Max - 1) := Byte (16#DF#) & Byte (16#BF#);
      Exercise (S (S'First .. Max - 1), W & Word (16#7FF#));
      S (Max - 2 .. Max) := Byte (16#E0#) & Byte (16#A0#) & Byte (16#80#);
      Exercise (S, W & Word (16#800#));
      Compare (S (S'First .. Max - 1));
   end;
   --  Both twelve-byte halves are live, including the final destination
   --  byte at Positive'Last. Exercise both sides of the surrogate range.
   declare
      T        : constant Wide_String (Max - 7 .. Max) :=
        (Max - 7 .. Max - 4 => Word (16#D7FF#),
         Max - 3 .. Max     => Word (16#E000#));
      R        : String (Max - 23 .. Max);
      Expected : constant String :=
        Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
          ((1 .. 4 => Wide_Wide_Character'Val (16#D7FF#),
            5 .. 8 => Wide_Wide_Character'Val (16#E000#)));
   begin
      if Worker = 1 then
         To_UTF8 (T, R, N, OK);
         Check
           (OK and then N = R'Length and then R = Expected,
            "full UTF-8 store");
      end if;
      Reject
        (Wide_String'(1 .. 8 => 'x')
         & Word (16#D800#)
         & Word (16#D800#)
         & Word (16#DC00#));
      Reject
        (Wide_String'(1 .. 8 => 'x')
         & Word (16#DC00#)
         & Word (16#D800#)
         & Word (16#DC00#));
   end;
   Report;
end Unicode_Tests;
