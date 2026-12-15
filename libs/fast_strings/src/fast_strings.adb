with Interfaces; use Interfaces;

package body Fast_Strings
  with SPARK_Mode
is

   --  Reduce comparisons over a fixed-size slice without early exits.
   --  Only a possible hit or the final chunk needs a position search.

   Scan_Size : constant := 256;

   function Contains (Data : String; Item : Character) return Boolean
   with
     Inline_Always,
     Pre  => Data'Length = Scan_Size,
     Post => Contains'Result = (for some C of Data => C = Item)
   is
      Found : Boolean := False;
   begin
      for I in Data'Range loop
         Found := Found or (Data (I) = Item);
         pragma
           Loop_Invariant
             (Found = (for some J in Data'First .. I => Data (J) = Item));
      end loop;
      return Found;
   end Contains;

   function Find (S : String; Item : Character) return Natural is
      Start : Integer := S'First;
   begin
      if S'Length = 0 then
         return 0;
      elsif S (Start) = Item then
         return Start;
      end if;

      while Start <= S'Last - Scan_Size loop
         pragma Loop_Invariant (Start in S'Range);
         pragma
           Loop_Invariant (for all J in S'First .. Start - 1 => S (J) /= Item);
         pragma Loop_Variant (Increases => Start);
         exit when Contains (S (Start .. Start + (Scan_Size - 1)), Item);
         Start := Start + Scan_Size;
      end loop;
      for I in Start .. S'Last loop
         if S (I) = Item then
            return I;
         end if;
         pragma Loop_Invariant (for all J in S'First .. I => S (J) /= Item);
      end loop;
      return 0;
   end Find;

   ------------------
   -- Reverse_Find --
   ------------------

   function Reverse_Find (S : String; Item : Character) return Natural is
      Stop : Integer := S'Last;
   begin
      if S'Length = 0 then
         return 0;
      elsif S (Stop) = Item then
         return Stop;
      end if;

      while Stop - Scan_Size >= S'First loop
         pragma Loop_Invariant (Stop in S'Range);
         pragma
           Loop_Invariant
             (for all J in S'Range => (if J > Stop then S (J) /= Item));
         pragma Loop_Variant (Decreases => Stop);
         exit when Contains (S (Stop - (Scan_Size - 1) .. Stop), Item);
         Stop := Stop - Scan_Size;
      end loop;
      for I in reverse S'First .. Stop loop
         if S (I) = Item then
            return I;
         end if;
         pragma Loop_Invariant (for all J in I .. S'Last => S (J) /= Item);
      end loop;
      return 0;
   end Reverse_Find;

   --  Test a block of possible starts in parallel. Only a rejection
   --  is conclusive. A candidate still needs a full comparison.
   Probe_Size : constant := 128;
   subtype Probe is String (1 .. Probe_Size);

   function May_Match (S, Pattern : String; From : Positive) return Boolean
   with
     Inline_Always,
     Pre  =>
       Pattern'Length in 1 .. S'Length
       and then From in S'Range
       and then S'Last - From >= Pattern'Length - 1
       and then S'Last - From - (Pattern'Length - 1) >= Probe_Size - 1,
     Post =>
       (if not May_Match'Result
        then
          (for all J in From .. From + (Probe_Size - 1) =>
             not Matches (S, Pattern, J)))
   is
      Mid  : constant Natural := Pattern'Length / 2;
      Tail : constant Natural := Pattern'Length - 1;
      To   : constant Positive := From + (Probe_Size - 1);
      A    : constant Character := Pattern (Pattern'First);
      B    : constant Character := Pattern (Pattern'First + Mid);
      C    : constant Character := Pattern (Pattern'Last);

      --  Sliding the three slices to identical bounds lets GCC compare
      --  corresponding bytes without an index check on each iteration.
      function Possible (First, Middle, Last : Probe) return Boolean
      with
        Inline_Always,
        Pre  =>
          From in S'Range
          and then To <= S'Last
          and then Mid <= Tail
          and then Tail <= S'Last - To
          and then First = S (From .. To)
          and then Middle = S (From + Mid .. To + Mid)
          and then Last = S (From + Tail .. To + Tail),
        Post =>
          Possible'Result
          = (for some J in From .. To =>
               S (J) = A and S (J + Mid) = B and S (J + Tail) = C)
      is
         Found : Boolean := False;
      begin
         for I in Probe'Range loop
            Found :=
              Found or (First (I) = A and Middle (I) = B and Last (I) = C);
            pragma
              Loop_Invariant
                (Found
                   = (for some J in From .. From - 1 + I =>
                        S (J) = A and S (J + Mid) = B and S (J + Tail) = C));
         end loop;
         return Found;
      end Possible;
   begin
      return
        Possible
          (S (From .. To),
           S (From + Mid .. To + Mid),
           S (From + Tail .. To + Tail));
   end May_Match;

   --  Search only the possible starting positions. Specialize on the
   --  direction so the two searches share the same bounds and proof.
   function Search (S, Pattern : String; Backward : Boolean) return Natural
   with
     Inline_Always,
     Post =>
       (if Search'Result = 0
        then (for all I in S'Range => not Matches (S, Pattern, I))
        else
          Search'Result in S'Range
          and then Matches (S, Pattern, Search'Result)
          and then (for all I in S'Range =>
                      (if (if Backward
                           then I > Search'Result
                           else I < Search'Result)
                       then not Matches (S, Pattern, I))))
   is
      Lo, Hi : Positive;
      Hit    : Natural;
      Anchor : Natural := 0;
   begin
      if Pattern'Length = 0 or else Pattern'Length > S'Length then
         return 0;
      end if;

      Lo := S'First;
      Hi := S'Last - (Pattern'Length - 1);
      loop
         pragma
           Loop_Invariant
             (Lo in S'First .. Hi and Hi <= S'Last - (Pattern'Length - 1));
         pragma
           Loop_Invariant
             (for all J in S'Range =>
                (if J not in Lo .. Hi then not Matches (S, Pattern, J)));
         pragma Loop_Invariant (Anchor < Pattern'Length);
         pragma Loop_Variant (Decreases => Hi - Lo);
         declare
            Key : constant Character := Pattern (Pattern'First + Anchor);
         begin
            Hit :=
              (if Backward
               then Reverse_Find (S (Lo + Anchor .. Hi + Anchor), Key)
               else Find (S (Lo + Anchor .. Hi + Anchor), Key));
         end;
         if Hit = 0 then
            return 0;
         end if;

         Hit := Hit - Anchor;
         if S (Hit .. Hit + (Pattern'Length - 1)) = Pattern then
            return Hit;
         end if;

         if Backward then
            exit when Hit = Lo;
            Hi := Hit - 1;
         else
            exit when Hit = Hi;
            Lo := Hit + 1;
         end if;

         --  A common first byte can force a full comparison at every
         --  position. After the first rejection, filter on a mismatching
         --  byte instead. Pay for the extra scan only once.
         if Anchor = 0 then
            for J in 1 .. Pattern'Length - 1 loop
               if S (Hit + J) /= Pattern (Pattern'First + J) then
                  Anchor := J;
                  exit;
               end if;
            end loop;
         elsif S'Length - Pattern'Length >= Probe_Size - 1 then
            --  Both filters have produced false positives. Check three
            --  bytes together before trying individual candidates again.
            --  Overlap the preceding block for a short final window.
            loop
               pragma
                 Loop_Invariant
                   (Lo in Lo'Loop_Entry .. Hi and Hi <= Hi'Loop_Entry);
               pragma
                 Loop_Invariant
                   (for all J in S'Range =>
                      (if J not in Lo .. Hi then not Matches (S, Pattern, J)));
               pragma Loop_Variant (Decreases => Hi - Lo);
               exit when
                 May_Match
                   (S,
                    Pattern,
                    (if Backward
                     then Integer'Max (S'First, Hi - (Probe_Size - 1))
                     else
                       Integer'Min
                         (Lo,
                          S'Last - (Pattern'Length - 1) - (Probe_Size - 1))));
               if Hi - Lo < Probe_Size then
                  return 0;
               elsif Backward then
                  Hi := Hi - Probe_Size;
               else
                  Lo := Lo + Probe_Size;
               end if;
            end loop;
         end if;
      end loop;
      return 0;
   end Search;

   function Find (S, Pattern : String) return Natural
   is (Search (S, Pattern, False));

   function Reverse_Find (S, Pattern : String) return Natural
   is (Search (S, Pattern, True));

   -----------
   -- Count --
   -----------

   function Count (S : String; Item : Character) return Natural is
      --  Seven 32-byte vectors fit in a byte counter, even if every
      --  character matches. Widen only once per block.
      Width : constant := 224;
      subtype Block is String (1 .. Width);

      Done : Natural := 0;

      function Tally (Data : Block) return Unsigned_8
      with
        Inline_Always,
        Pre  =>
          Done <= S'Length - Width
          and then Data = S (S'First + Done .. S'First - 1 + Done + Width),
        Post =>
          Natural (Tally'Result) + Prefix_Count (S, Item, Done)
          = Prefix_Count (S, Item, Done + Width)
      is
         Part : Unsigned_8 := 0;
      begin
         for J in Data'Range loop
            Part := Part + Boolean'Pos (Data (J) = Item);
            pragma Loop_Invariant (Natural (Part) <= J);
            pragma
              Loop_Invariant
                (Natural (Part) + Prefix_Count (S, Item, Done)
                   = Prefix_Count (S, Item, Done + J));
         end loop;
         return Part;
      end Tally;

      Total : Unsigned_32 := 0;
   begin
      while S'Length - Done >= Width loop
         pragma Loop_Invariant (Done <= S'Length);
         pragma
           Loop_Invariant (Total = Unsigned_32 (Prefix_Count (S, Item, Done)));
         pragma Loop_Variant (Increases => Done);
         Total :=
           Total
           + Unsigned_32
               (Tally (S (S'First + Done .. S'First - 1 + Done + Width)));
         Done := Done + Width;
      end loop;

      if Done < S'Length then
         for I in S'First + Done .. S'Last loop
            Total := Total + Boolean'Pos (S (I) = Item);
            pragma
              Loop_Invariant
                (Total
                   = Unsigned_32 (Prefix_Count (S, Item, I - S'First + 1)));
         end loop;
      end if;
      return Natural (Total);
   end Count;

   -------------
   -- Replace --
   -------------

   procedure Replace (S : in out String; From, To : Character) is
   begin
      for I in S'Range loop
         S (I) := (if S (I) = From then To else S (I));
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) = From then To else S'Loop_Entry (J)));
      end loop;
   end Replace;

   --------------
   -- Is_ASCII --
   --------------

   function ASCII_Chunk (S : String) return Boolean
   with
     Inline_Always,
     Pre  => S'Length = Scan_Size,
     Post => ASCII_Chunk'Result = (for all C of S => C <= ASCII.DEL)
   is
      Bits : Unsigned_8 := 0;
   begin
      for I in S'Range loop
         Bits := Bits or Character'Pos (S (I));
         pragma
           Loop_Invariant
             ((Bits < 128)
                = (for all J in S'First .. I => S (J) <= ASCII.DEL));
      end loop;
      return Bits < 128;
   end ASCII_Chunk;

   function ASCII_Prefix (S : String) return Natural
   with
     Post =>
       ASCII_Prefix'Result <= S'Length
       and then (if ASCII_Prefix'Result < S'Length
                 then S (S'First + ASCII_Prefix'Result) > ASCII.DEL)
       and then (for all J in S'Range =>
                   (if J - S'First < ASCII_Prefix'Result
                    then S (J) <= ASCII.DEL))
   is
      Start : Integer := S'First;
   begin
      if S'Length = 0 then
         return 0;
      end if;
      while Start <= S'Last - Scan_Size loop
         pragma Loop_Invariant (Start in S'Range);
         pragma
           Loop_Invariant
             (for all J in S'First .. Start - 1 => S (J) <= ASCII.DEL);
         pragma Loop_Variant (Increases => Start);
         exit when not ASCII_Chunk (S (Start .. Start + (Scan_Size - 1)));
         Start := Start + Scan_Size;
      end loop;
      for I in Start .. S'Last loop
         if S (I) > ASCII.DEL then
            return I - S'First;
         end if;
         pragma
           Loop_Invariant (for all J in S'First .. I => S (J) <= ASCII.DEL);
      end loop;
      return S'Length;
   end ASCII_Prefix;

   function Is_ASCII (S : String) return Boolean
   is (ASCII_Prefix (S) = S'Length);

   --  A lead byte requires a continuation at the next position, the next
   --  two positions for E0..EF and the next three for F0..F4.
   function Needs_Trail (A, B, C : Character) return Boolean
   is (Character'Pos (A) >= 16#F0#
       or Character'Pos (B) >= 16#E0#
       or Character'Pos (C) >= 16#C2#);

   --  Check D using just its three predecessors. The second-byte
   --  restrictions exclude overlong encodings, surrogates and values
   --  above U+10FFFF. Keep the tests independent for vectorization.
   function Allowed (A, B, C, D : Character) return Boolean
   is (Character'Pos (D) not in 16#C0# .. 16#C1#
       and Character'Pos (D) <= 16#F4#
       and ((Character'Pos (D) in 16#80# .. 16#BF#) = Needs_Trail (A, B, C))
       and (Character'Pos (C) /= 16#E0# or Character'Pos (D) >= 16#A0#)
       and (Character'Pos (C) /= 16#ED# or Character'Pos (D) < 16#A0#)
       and (Character'Pos (C) /= 16#F0# or Character'Pos (D) >= 16#90#)
       and (Character'Pos (C) /= 16#F4# or Character'Pos (D) < 16#90#))
   with Inline_Always;

   --  Missing predecessors at the left edge behave like ASCII.
   function Byte_At (S : String; I : Integer) return Character
   is (if I in S'Range then S (I) else ASCII.NUL);

   function Valid_At (S : String; I : Positive) return Boolean
   is (Allowed
         (Byte_At (S, I - 3), Byte_At (S, I - 2), Byte_At (S, I - 1), S (I)))
   with Pre => I in S'Range;

   function Complete (S : String) return Boolean
   is (S'Length = 0
       or else not Needs_Trail
                     (Byte_At (S, S'Last - 2),
                      Byte_At (S, S'Last - 1),
                      S (S'Last)));

   function Valid_UTF8 (S : String) return Boolean
   is (Complete (S) and then (for all I in S'Range => Valid_At (S, I)));

   function Valid_Block (Data : String) return Boolean
   with
     Inline_Always,
     Pre  => Data'Length > 3,
     Post =>
       Valid_Block'Result
       = (for all I in Data'First + 3 .. Data'Last => Valid_At (Data, I))
   is
      OK : Boolean := True;
   begin
      for I in Data'First + 3 .. Data'Last loop
         OK :=
           OK and Allowed (Data (I - 3), Data (I - 2), Data (I - 1), Data (I));
         pragma
           Loop_Invariant
             (OK = (for all J in Data'First + 3 .. I => Valid_At (Data, J)));
      end loop;
      return OK;
   end Valid_Block;

   function Is_UTF8 (S : String) return Boolean is
      Done : Natural := ASCII_Prefix (S);
   begin
      if not Complete (S) then
         return False;
      end if;
      while Done < S'Length loop
         pragma Loop_Invariant (Done <= S'Length);
         pragma
           Loop_Invariant
             (for all J in S'Range =>
                (if J - S'First < Done then Valid_At (S, J)));
         pragma Loop_Variant (Increases => Done);
         if Done >= 3 then
            declare
               Last : constant Positive :=
                 Done + Natural'Min (Scan_Size, S'Length - Done);
            begin
               if not Valid_Block
                        (S (S'First + Done - 3 .. S'First - 1 + Last))
               then
                  return False;
               end if;
               Done := Last;
            end;
         else
            if not Valid_At (S, S'First + Done) then
               return False;
            end if;
            Done := Done + 1;
         end if;
      end loop;
      return True;
   end Is_UTF8;

   --------------------
   -- To_Lower_ASCII --
   --------------------

   procedure To_Lower_ASCII (S : in out String) is
   begin
      for I in S'Range loop
         S (I) :=
           (if S (I) in 'A' .. 'Z'
            then Character'Val (Character'Pos (S (I)) + 32)
            else S (I));
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) in 'A' .. 'Z'
                   then Character'Val (Character'Pos (S'Loop_Entry (J)) + 32)
                   else S'Loop_Entry (J)));
      end loop;
   end To_Lower_ASCII;

   --------------------
   -- To_Upper_ASCII --
   --------------------

   procedure To_Upper_ASCII (S : in out String) is
   begin
      for I in S'Range loop
         S (I) :=
           (if S (I) in 'a' .. 'z'
            then Character'Val (Character'Pos (S (I)) - 32)
            else S (I));
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) in 'a' .. 'z'
                   then Character'Val (Character'Pos (S'Loop_Entry (J)) - 32)
                   else S'Loop_Entry (J)));
      end loop;
   end To_Upper_ASCII;

end Fast_Strings;
