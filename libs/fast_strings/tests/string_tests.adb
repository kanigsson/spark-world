with Ada.Characters.Handling;
with Fast_Strings; use Fast_Strings;
with Test_Checks;  use Test_Checks;

procedure String_Tests is

   --------------
   -- Exercise --
   --------------

   procedure Exercise (S : String; Item, New_Item : Character) is
      First, Last, Matches           : Natural := 0;
      All_ASCII                      : Boolean := True;
      Replaced, Lower, Upper, Actual : String := S;
   begin
      for I in S'Range loop
         if S (I) = Item then
            if First = 0 then
               First := I;
            end if;
            Last := I;
            Matches := Matches + 1;
            Replaced (I) := New_Item;
         end if;
         if Character'Pos (S (I)) < 128 then
            Lower (I) := Ada.Characters.Handling.To_Lower (S (I));
            Upper (I) := Ada.Characters.Handling.To_Upper (S (I));
         else
            All_ASCII := False;
         end if;
      end loop;

      Check (Find (S, Item) = First, "first occurrence");
      Check (Reverse_Find (S, Item) = Last, "last occurrence");
      Check (Count (S, Item) = Matches, "count");
      Check (Is_ASCII (S) = All_ASCII, "ASCII classification");
      Replace (Actual, Item, New_Item);
      Check (Actual = Replaced, "replacement");
      Actual := S;
      To_Lower_ASCII (Actual);
      Check (Actual = Lower, "lowercase");
      Actual := S;
      To_Upper_ASCII (Actual);
      Check (Actual = Upper, "uppercase");
   end Exercise;

   procedure Search (S, Pattern : String) is
      First, Last : Natural := 0;
   begin
      if Pattern'Length in 1 .. S'Length then
         for I in S'First .. S'Last - (Pattern'Length - 1) loop
            if (for all K in 0 .. Pattern'Length - 1 =>
                  S (I + K) = Pattern (Pattern'First + K))
            then
               if First = 0 then
                  First := I;
               end if;
               Last := I;
            end if;
         end loop;
      end if;
      Check (Find (S, Pattern) = First, "first substring");
      Check (Reverse_Find (S, Pattern) = Last, "last substring");
   end Search;

   --  Independent decoder. Reconstruct scalar values and check their
   --  minimum encoding widths instead of inspecting overlapping windows.
   function Decodes (S : String) return Boolean is
      Left, Value, Minimum : Natural := 0;
   begin
      for C of S loop
         declare
            B : constant Natural := Character'Pos (C);
         begin
            if Left > 0 then
               if B not in 128 .. 191 then
                  return False;
               end if;
               Value := 64 * Value + B mod 64;
               Left := Left - 1;
               if Left = 0
                 and then (Value not in Minimum .. 16#10_FFFF#
                           or Value in 16#D800# .. 16#DFFF#)
               then
                  return False;
               end if;
            else
               case B is
                  when 0 .. 127   =>
                     null;

                  when 192 .. 223 =>
                     Left := 1;
                     Minimum := 128;
                     Value := B mod 32;

                  when 224 .. 239 =>
                     Left := 2;
                     Minimum := 2048;
                     Value := B mod 16;

                  when 240 .. 247 =>
                     Left := 3;
                     Minimum := 65536;
                     Value := B mod 8;

                  when others     =>
                     return False;
               end case;
            end if;
         end;
      end loop;
      return Left = 0;
   end Decodes;

   procedure UTF8_Tests is
      --  Both sides of each UTF-8 byte-class boundary, including the
      --  special second-byte ranges after E0, ED, F0 and F4.
      Samples : constant array (Positive range <>) of Natural :=
        [0,
         127,
         128,
         143,
         144,
         159,
         160,
         191,
         192,
         193,
         194,
         223,
         224,
         225,
         236,
         237,
         238,
         239,
         240,
         241,
         243,
         244,
         245,
         255];
      Word    : String (12 .. 15);
      Data    : String (Positive'Last - 524 .. Positive'Last);
      Four    : constant String :=
        [Character'Val (16#F4#),
         Character'Val (16#8F#),
         Character'Val (16#BF#),
         Character'Val (16#BF#)];

      procedure Enumerate (N : Natural) is
         S : String renames Word (Word'First .. Word'First - 1 + N);
      begin
         Check (Is_UTF8 (S) = Decodes (S), "UTF-8 byte classes");
         if N < Word'Length then
            for B of Samples loop
               Word (Word'First + N) := Character'Val (B);
               Enumerate (N + 1);
            end loop;
         end if;
      end Enumerate;
   begin
      Enumerate (0);
      --  Move a sequence through the block boundary and the end of a
      --  slice, then corrupt each byte in turn.
      for I in Data'First + 4 .. Data'Last - 3 loop
         Data := [others => 'a'];
         Data (Data'First .. Data'First + 3) := Four;
         Data (I .. I + 3) := Four;
         Check (Is_UTF8 (Data), "split UTF-8");
         for J in I .. I + 3 loop
            Data (J) := ASCII.NUL;
            Check (not Is_UTF8 (Data), "corrupt UTF-8");
            Data (J) := Four (J - I + 1);
         end loop;
      end loop;
   end UTF8_Tests;

   procedure Block_Tests is
      Data    : String (Positive'Last - 519 .. Positive'Last);
      Pattern : constant String (Positive'Last - 3 .. Positive'Last) := "aaab";
   begin
      Data := [others => 'a'];
      for N in 220 .. Data'Length loop
         if N mod 224 in 0 .. 2 | 222 .. 223
           or else N mod 256 in 0 .. 2 | 254 .. 255
         then
            Exercise (Data (Data'Last - (N - 1) .. Data'Last), 'a', 'z');
         end if;
      end loop;
      for I in Data'First .. Data'Last loop
         Data (I) := 'b';
         Search (Data, Pattern);
         if I mod 32 = 0 then
            Exercise (Data, 'b', 'a');
            Data (I) := Character'Last;
            Exercise (Data, Character'Last, 'a');
         end if;
         Data (I) := 'a';
      end loop;
      --  Reject several candidates on both sides of a real match.
      --  This activates the three-byte filter in both directions.
      for K in 0 .. 31 loop
         declare
            I : constant Positive := Data'First + 16 * K;
         begin
            Data (I .. I + 15) := "the three trees ";
         end;
      end loop;
      Search (Data, "there ");
      for K in 120 .. 140 loop
         declare
            Pat   : String renames Data (Data'First + K .. Data'First + K + 5);
            Saved : constant String := Pat;
         begin
            Pat := "there ";
            Search (Data, Pat);
            Pat := Saved;
         end;
      end loop;
   end Block_Tests;

   Bytes  : String (17 .. 272);
   Buffer : String (1 .. 192);
   Edge   : constant String (Positive'Last - 64 .. Positive'Last) :=
     [Positive'Last => 'X', others => 'a'];
begin
   Start ("fast_strings", Stop_On_Fail => True);
   Block_Tests;
   UTF8_Tests;
   Search ("", "");
   Search ("", "abc");
   Search ("abc", "");
   Search ("abc", "abcd");
   Search ("ababa", "aba");
   Search ("aaaa", "aa");
   Search ("bbbaaabaaabaaa", "aaab");
   Search ("x" & ASCII.NUL & "x", ASCII.NUL & "x");
   Search (Edge, Edge);
   Search (Edge, "X");
   Search (Edge, "aX");
   Exercise ("", 'x', 'y');
   Exercise ("aaaa", 'a', 'a');
   Exercise ("a" & ASCII.NUL & "aa", 'a', ASCII.NUL);
   Exercise (Edge, 'X', 'x');
   Exercise (Edge, 'a', 'b');
   Exercise (Edge, 'z', 'a');

   for C in Character loop
      Bytes (Bytes'First + Character'Pos (C)) := C;
   end loop;
   for C in Character loop
      Exercise (Bytes, C, ASCII.NUL);
   end loop;

   --  Vary alignment, length, and position across vector boundaries.
   --  Matching bytes immediately outside the slice must remain untouched.
   for Offset in 1 .. 32 loop
      for Length in 0 .. 97 loop
         declare
            First : constant Positive := Offset + 1;
            Last  : constant Positive := Offset + Length;
            Slice : String renames Buffer (First .. Last);
         begin
            Buffer := [others => Character'Last];
            Slice := [others => 'a'];
            Exercise (Slice, Character'Last, 'x');
            if Length > 0 then
               Slice (First + Offset mod Length) := Character'Last;
               Exercise (Slice, Character'Last, 'x');
            end if;
            Replace (Slice, Character'Last, 'a');
            Check
              (Buffer (First - 1) = Character'Last
               and then Buffer (Last + 1) = Character'Last
               and then (for all C of Slice => C = 'a'),
               "slice bounds");
         end;
      end loop;
   end loop;
   Report;
end String_Tests;
