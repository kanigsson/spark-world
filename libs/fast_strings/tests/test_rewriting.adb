with Fast_Strings.Buffers;   use Fast_Strings.Buffers;
with Test_Checks;            use Test_Checks;
with Fast_Strings.Rewriting; use Fast_Strings.Rewriting;

procedure Test_Rewriting is
   procedure Verify
     (Input, Needle, Replacement, Expected : String;
      Read                                 : Natural;
      Capacity                             : Natural := 32)
   is
      Output : String (Positive'Last - Capacity + 1 .. Positive'Last) :=
        [others => '#'];
      Stop   : Cursor;
   begin
      Replace_All (Input, Needle, Replacement, Output, Stop);
      Check (Stop = (Read, Expected'Length));
      Check (Slice (Output, 0, Stop.Written) = Expected);
      Check
        (for all K in Stop.Written .. Output'Length - 1 =>
           Output (Output'First + K) = '#');
   end Verify;

   --  Each bit selects a boundary after an input byte. Exhaust all
   --  partitions, including a separate empty flush at the end.
   procedure Partitions (Input, Needle, Replacement : String) is
      Expected, Actual : String (1 .. 64) := [others => ' '];
      Whole, Step      : Cursor;
   begin
      Replace_All (Input, Needle, Replacement, Expected, Whole);
      Check (Whole.Consumed = Input'Length);
      for Capacity in Integer'Max (1, Replacement'Length) .. 6 loop
         for Mask in 0 .. 2**Input'Length - 1 loop
            declare
               Read, Written : Natural := 0;
               Buffer        : String (7 .. 6 + Capacity) := [others => '#'];
               procedure Feed (Last : Natural; Final : Boolean) is
               begin
                  loop
                     Replace_All
                       (Slice (Input, Read, Last - Read),
                        Needle,
                        Replacement,
                        Buffer,
                        Step,
                        Final);
                     Actual (Written + 1 .. Written + Step.Written) :=
                       Slice (Buffer, 0, Step.Written);
                     Written := Written + Step.Written;
                     Read := Read + Step.Consumed;
                     exit when
                       Read = Last
                       or else (not Final
                                and then Last - Read < Needle'Length);
                     if Step.Consumed = 0 then
                        raise Program_Error with "stalled";
                     end if;
                  end loop;
               end Feed;
            begin
               for I in 1 .. Input'Length loop
                  if Mask / (2**(I - 1)) mod 2 = 1 then
                     Feed (I, False);
                  end if;
               end loop;
               Feed (Input'Length, True);
               Check ((Read, Written) = Whole);
               Check (Actual (1 .. Written) = Expected (1 .. Whole.Written));
            end;
         end loop;
      end loop;
   end Partitions;
   S     : constant String (Positive'Last - 4 .. Positive'Last) := "ababa";
   Empty : String (12 .. 11);
   Stop  : Cursor;
begin
   Verify ("", "ab", "x", "", 0);
   Verify (S, "aba", "x", "xba", 5);
   Verify ("aaaaa", "aa", "b", "bba", 5);
   Verify ("aaaa", "a", "aa", "aaaaaaaa", 4);
   Verify ("baabaab", "aa", "", "bbb", 7);
   Verify ("abc", "abcd", "!", "abc", 3);
   Verify ("a" & ASCII.NUL & "b", "" & ASCII.NUL, "!", "a!b", 3);
   Verify ("aaabc", "ab", "WXYZ", "aa", 2, 5);
   Verify ("aaabc", "ab", "WXYZ", "aaWXYZ", 4, 6);
   Replace_All ("aabb", "aa", "", Empty, Stop);
   Check (Stop = (2, 0));
   Partitions (S, "aba", "xyz!");
   Partitions ("abaababa", "aba", "");
   Partitions ("aaaaaaaaa", "aa", "x");
   Partitions ("ababa", "ababa!", "x");
   Partitions ("ab", "a", "abc");
   Partitions ("", "xy", "");
end Test_Rewriting;
