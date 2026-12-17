with Accounting;
with Witnesses;
with Fields;
with Frames;
with Interfaces;  use Interfaces;
with Overlaps;
with Permutations;
with Prefixes;
with Searches;
with Sliding;
with Suffixes;
with Subtotals;
with Test_Checks; use Test_Checks;

procedure Check_Patterns is
   procedure Check_Subtotals is
      Text  : String (1 .. 260) := [others => 'x'];
      Sizes : Subtotals.Lengths (1 .. 90) := [others => 3];
   begin
      Check (Subtotals.Window (Text, 'x', 5, 255) = 255);
      Check (Subtotals.Batch (Sizes, 5, 85) = 255);
      Check (Subtotals.Window ("", 'x', 0, 0) = 0);
      Check (Subtotals.Batch (Sizes, 90, 0) = 0);
      for I in 1 .. 85 loop
         Text (5 + I) := 'o';
         Sizes (5 + I) := 1;
         Check (Subtotals.Window (Text, 'x', 5, 255) = 255 - I);
         Check (Subtotals.Batch (Sizes, 5, 85) = 255 - 2 * I);
      end loop;
   end Check_Subtotals;

   procedure Check_Sliding is
      -- The second slice ends at the largest possible string index.
      S     : String (Positive'Last - Sliding.Width - 6 .. Positive'Last) :=
        [others => '0'];
      Start : constant Positive := S'First + 2;
   begin
      Check (not Sliding.Has_Pair (S, Start, 5, 'a', 'b'));
      Check (Sliding.Has_Pair (S, Start, 0, '0', '0'));
      Check (Sliding.All_Digits (S, Start));
      for I in Start .. S'Last - 5 loop
         S (I) := 'a';
         S (I + 5) := 'b';
         Check (Sliding.Has_Pair (S, Start, 5, 'a', 'b'));
         Check (not Sliding.Has_Pair (S, Start, 4, 'a', 'b'));
         Check (not Sliding.All_Digits (S, Start));
         S (I) := '0';
         S (I + 5) := '0';
      end loop;
   end Check_Sliding;

   procedure Check_Frames is
      Original : constant String (40 .. 46) := "a1b23cd";
      S        : String (Original'Range);
   begin
      for First in S'Range loop
         for Last in S'Range loop
            S := Original;
            Frames.Fill (S, First, Last, '#');
            Check (S (S'First .. First - 1) = Original (S'First .. First - 1));
            Check (S (First .. Last) = String'(First .. Last => '#'));
            Check (S (Last + 1 .. S'Last) = Original (Last + 1 .. S'Last));
         end loop;
      end loop;
      S := Original;
      Frames.Redact (S);
      Check (S = "a*b**cd");
   end Check_Frames;

   procedure Check_Fields is
      Values : constant array (Positive range <>) of Unsigned_16 :=
        [0, 1, 16#8000#, 16#A55A#, 16#FFFF#];
   begin
      for X of Values loop
         for I in Fields.Distance loop
            Check
              (Natural (Fields.Round_Down (X, I))
               = Natural (X) - Natural (X) mod 2**I);
            for W in 0 .. Natural'Min (15, 16 - I) loop
               Check
                 (Natural (Fields.Extract (X, I, W))
                  = Natural (X) / 2**I mod 2**W);
            end loop;
         end loop;
      end loop;
   end Check_Fields;

   procedure Check_Prefixes is
      Text  : constant String := "0101100";
      Saved : Natural := 0;
   begin
      Check (Prefixes.Resume ("", 0, 0) = 0);
      Check (Prefixes.Maximum ([]) = 0);
      Check (Prefixes.Maximum ([3, Natural'Last, 1]) = Natural'Last);
      for I in 0 .. Text'Length loop
         Check (Prefixes.Resume (Text, I, Saved) = 3);
         if I < Text'Length and then Text (I + 1) = '1' then
            Saved := Saved + 1;
         end if;
      end loop;
   end Check_Prefixes;

   procedure Check_Witnesses is
      use Witnesses;
   begin
      Check (not Has_Drop ([]));
      Check (not Has_Drop ([1]));
      Check (not Has_Drop ([1, 1, 2, 2]));
      Check (Has_Drop ([Integer'Last, Integer'First]));
      Check (Maximum ([Integer'First]) = Integer'First);
      for I in 1 .. 10 loop
         declare
            A : Samples (1 .. 10) := [others => -5];
         begin
            A (I) := -1;
            Check (Maximum (A) = -1);
            Check (Has_Drop (A) = (I < A'Last));
         end;
      end loop;
   end Check_Witnesses;

   procedure Check_Accounting is
      use Accounting;
      B : Bitmap := [others => False];
   begin
      for I in Slot loop
         Reserve (B, I);
         Check (B (I));
         if I < Slot'Last then
            Move (B, I, Slot'Last);
            Check (not B (I) and B (Slot'Last));
            Move (B, Slot'Last, I);
            Check (B (I) and not B (Slot'Last));
         end if;
      end loop;
      Check (B = Bitmap'[others => True]);
   end Check_Accounting;
   procedure Check_Permutations is
      use Permutations;

      procedure Exercise (Input : String) is
         A        : String (Input'Range);
         B        : String := Input;
         Expected : String (Input'Range);
         Next     : Positive := 1;
      begin
         -- Independent reference, emitting each character in alphabet order.
         for X in Character loop
            for C of Input loop
               if C = X then
                  Expected (Next) := C;
                  Next := Next + 1;
               end if;
            end loop;
         end loop;
         Agree (A, B);
         Check (A = Expected);
         Check (B = Expected);
         Idempotent (A);
         Check (A = Expected);
      end Exercise;

      Text : String (1 .. 5);
   begin
      -- Each omitted hypothesis admits distinct results.
      pragma Assert (Same_Values ("ab", "ba") and not Ordered ("ba"));
      pragma
        Assert
          (Ordered ("aab")
             and Ordered ("abb")
             and not Same_Values ("aab", "abb"));

      for N in 0 .. Text'Length loop
         for Code in 0 .. 3**N - 1 loop
            for I in 1 .. N loop
               Text (I) :=
                 Character'Val (Character'Pos ('a') + Code / 3**(I - 1) mod 3);
            end loop;
            Exercise (Text (1 .. N));
         end loop;
      end loop;
      Exercise ("zyxwvutsrqponmlk");
      Exercise ("abacabadabacaba");
      Exercise ([Character'Last, Character'First, Character'Last]);
   end Check_Permutations;

   procedure Check_Searches is
      procedure Exercise (S : String; X : Character) is
         First, Last : Natural := 0;
      begin
         for From in S'First .. S'Last + 1 loop
            declare
               Total, Position : Natural := 0;
            begin
               for K in From .. S'Last loop
                  if S (K) = X then
                     Total := Total + 1;
                     if Position = 0 then
                        Position := K;
                     end if;
                  end if;
               end loop;
               Check (Suffixes.Count (S, From, X) = Total);
               Check (Suffixes.Find (S, From, X) = Position);
               if From = S'First then
                  First := Position;
               end if;
               if Position = From then
                  Last := From;
               end if;
            end;
         end loop;
         Check (Searches.First (S, X) = First);
         Check (Searches.Last (S, X) = Last);
      end Exercise;

      Text : String (41 .. 48);
      High : constant String (Positive'Last - 2 .. Positive'Last) := "aba";
   begin
      for N in 0 .. Text'Length loop
         for Code in 0 .. 2**N - 1 loop
            for I in 1 .. N loop
               Text (40 + I) :=
                 (if Code / 2**(I - 1) mod 2 = 0 then 'a' else 'b');
            end loop;
            Exercise (Text (41 .. 40 + N), 'a');
         end loop;
      end loop;
      Exercise (High (High'First .. High'Last - 1), 'b');
      Check (Suffixes.Find (High, High'First + 1, 'a') = High'Last);
      Check (Searches.First (High, 'a') = High'First);
      Check (Searches.Last (High, 'a') = High'Last);
   end Check_Searches;

   procedure Check_Overlaps is
      Text             : constant String (41 .. 46) := "abcdef";
      Actual, Expected : String (Text'Range);
   begin
      for A in Text'Range loop
         for B in Text'Range loop
            for C in Text'Range loop
               for D in Text'Range loop
                  Actual := Text;
                  Expected := Text;
                  for K in A .. B loop
                     Expected (K) := 'x';
                  end loop;
                  for K in C .. D loop
                     Expected (K) := 'y';
                  end loop;
                  Overlaps.Paint (Actual, A, B, C, D, 'x', 'y');
                  Check (Actual = Expected);
               end loop;
            end loop;
            if A < B then
               Actual := Text;
               Expected := Text;
               for Pass in 1 .. 2 loop
                  for K in reverse A + 1 .. B loop
                     Expected (K) := Expected (K - 1);
                  end loop;
               end loop;
               Overlaps.Shift_Twice (Actual, A, B);
               Check (Actual = Expected);
            end if;
         end loop;
      end loop;
   end Check_Overlaps;
begin
   Start ("proof patterns");
   Check_Subtotals;
   Check_Sliding;
   Check_Frames;
   Check_Fields;
   Check_Prefixes;
   Check_Witnesses;
   Check_Accounting;
   Check_Permutations;
   Check_Searches;
   Check_Overlaps;
   Report;
end Check_Patterns;
