package body BWT_Induced.Suffixes.Fast
  with SPARK_Mode
is
   type Slots is array (Positive range <>) of Integer;
   type Short_Symbol is range 0 .. 65535 with Size => 16;
   type Short_Text is array (Positive range <>) of Short_Symbol;
   procedure Sort_Names (T : Slots; K : Positive; SA : out Slots);

   --  Double the known prefixes only in groups which still contain ties.
   --  Each group's rank is its last slot, so singleton groups can disappear
   --  from the work list without changing the ranks of any other groups.
   procedure Refine (Pos : Slots; Index : in out Slots; Ordered : in out Slots)
   is
      M               : constant Natural := Pos'Length;
      A, Rank, Key    : Slots (1 .. M);
      type Group is record
         First, Last : Positive;
      end record;
      type Groups is array (Positive range <>) of Group;
      Open, Following : Groups (1 .. M / 2);
      Count, Used     : Natural := 0;
      Span            : Positive := 1;
      procedure Sort_Keys (First, Last : Positive) is
         I     : Integer := First;
         J     : Integer := Last;
         Pivot : Integer;
      begin
         if Last - First < 12 then
            for H in First + 1 .. Last loop
               declare
                  X : constant Integer := A (H);
                  K : constant Integer := Key (H);
                  D : Integer := H;
               begin
                  while D > First and then Key (D - 1) > K loop
                     Key (D) := Key (D - 1);
                     A (D) := A (D - 1);
                     D := D - 1;
                  end loop;
                  Key (D) := K;
                  A (D) := X;
               end;
            end loop;
         else
            Pivot := Key (First + (Last - First) / 2);
            loop
               while Key (I) < Pivot loop
                  I := I + 1;
               end loop;
               while Key (J) > Pivot loop
                  J := J - 1;
               end loop;
               exit when I > J;
               declare
                  X : constant Integer := A (I);
                  K : constant Integer := Key (I);
               begin
                  A (I) := A (J);
                  A (J) := X;
                  Key (I) := Key (J);
                  Key (J) := K;
               end;
               I := I + 1;
               J := J - 1;
               exit when I > J;
            end loop;
            if J > First then
               Sort_Keys (First, J);
            end if;
            if I < Last then
               Sort_Keys (I, Last);
            end if;
         end if;
      end Sort_Keys;
   begin
      for I in 1 .. M loop
         Index (Pos (I) / 2) := I;
      end loop;
      declare
         Last : Natural := M;
      begin
         for I in reverse 1 .. M loop
            declare
               V : constant Integer := Ordered (I);
            begin
               if V < 0 then
                  if Last > I + 1 then
                     Count := Count + 1;
                     Open (Count) := (I + 1, Last);
                  end if;
                  Last := I;
               end if;
               A (I) := Index (abs V / 2);
               Rank (A (I)) := Last;
            end;
         end loop;
         if Last > 1 then
            Count := Count + 1;
            Open (Count) := (1, Last);
         end if;
      end;
      while Count > 0 loop
         for G of Open (1 .. Count) loop
            for I in G.First .. G.Last loop
               declare
                  Q : constant Natural := A (I) + Span;
               begin
                  Key (I) := (if Q <= M then Rank (Q) else 0);
               end;
            end loop;
         end loop;
         Used := 0;
         for G of Open (1 .. Count) loop
            Sort_Keys (G.First, G.Last);
            declare
               Last : Natural := G.Last;
            begin
               for I in reverse G.First .. G.Last loop
                  Rank (A (I)) := Last;
                  if I = G.First or else Key (I - 1) /= Key (I) then
                     if I < Last then
                        Used := Used + 1;
                        Following (Used) := (I, Last);
                     end if;
                     Last := I - 1;
                  end if;
               end loop;
            end;
         end loop;
         Open (1 .. Used) := Following (1 .. Used);
         Count := Used;
         Span := Span * 2;
      end loop;
      for I in 1 .. M loop
         Ordered (I) := Pos (A (I));
      end loop;
   end Refine;

   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
   procedure Sort (T : Symbols; K : Positive; SA : out Slots);

   procedure Sort (T : Symbols; K : Positive; SA : out Slots) is
      N             : constant Natural := T'Length;
      subtype Alphabet is Natural range 0 .. K - 1;
      type Bins is array (Alphabet) of Integer;
      type Counts is array (Boolean, Boolean) of Natural;
      Hist          : array (Alphabet) of Counts :=
        [others => [others => [others => 0]]];
      Head, Tail    : Bins;
      M             : Natural := 0;
      Cur_L, Prev_L : Boolean := True;
      function Code (P : Positive) return Natural
      is (Symbol'Pos (T (P)))
      with Inline;

      procedure Order_LMS (Pos : Slots) is
         First                                      : constant Positive :=
           Pos (1);
         type Cursors is array (Alphabet, Boolean) of Integer;
         Write, End_At, Stamp                       : Cursors;
         Seed_End                                   : Bins;
         Left_Total, Right_Total, Seed_Total, Group : Natural := 0;
         Right_Base                                 : Natural;
         Last_L                                     : Boolean := False;

         function Mark (P : Positive; New_Group : Boolean) return Integer
         is (if New_Group then -P else P)
         with Inline;
      begin
         --  Only positions strictly after the first LMS endpoint belong
         --  to the queues. Remove the short initial fragment from the counts.
         for P in reverse 2 .. First loop
            Prev_L := Code (P - 1) + Boolean'Pos (Last_L) > Code (P);
            Hist (Code (P)) (Last_L, Prev_L) :=
              Hist (Code (P)) (Last_L, Prev_L) - 1;
            Last_L := Prev_L;
         end loop;
         for C in Alphabet loop
            Write (C, True) := Left_Total + 1;
            Left_Total :=
              Left_Total + Hist (C) (True, True) + Hist (C) (False, True);
            Seed_End (C) := Left_Total;
            Write (C, False) := Right_Total + 1;
            Right_Total :=
              Right_Total + Hist (C) (True, False) + Hist (C) (False, False);
            End_At (C, False) := Right_Total;
            Seed_Total :=
              Seed_Total
              + Hist (C) (False, True)
              + Boolean'Pos (C = Code (First));
            End_At (C, True) := Seed_Total;
         end loop;
         Right_Base := Natural'Max (M, Left_Total);
         for I in reverse 2 .. M loop
            declare
               P : constant Positive := Pos (I);
               C : constant Natural := Code (P);
            begin
               SA (Seed_End (C)) := P;
               Seed_End (C) := Seed_End (C) - 1;
            end;
         end loop;
         for C in Alphabet loop
            if Hist (C) (False, True) > 0 then
               SA (Seed_End (C) + 1) := -SA (Seed_End (C) + 1);
            end if;
            Write (C, False) := Write (C, False) + Right_Base;
            End_At (C, False) := End_At (C, False) + Right_Base;
         end loop;
         Stamp := [others => [others => 0]];
         declare
            C : constant Natural := Code (N);
            L : constant Boolean := T (N - 1) >= T (N);
         begin
            SA (Write (C, L)) := -N;
            Write (C, L) := Write (C, L) + 1;
         end;
         for I in 1 .. Left_Total loop
            declare
               V     : constant Integer := SA (I);
               P     : constant Positive := abs V - 1;
               C     : constant Natural := Code (P);
               L     : constant Boolean := T (P - 1) >= T (P);
               Value : Integer;
            begin
               Group := Group + Boolean'Pos (V < 0);
               Value := Mark (P, Stamp (C, L) /= Group);
               Stamp (C, L) := Group;
               SA (Write (C, L)) := Value;
               Write (C, L) := Write (C, L) + 1;
            end;
         end loop;
         --  The reverse scan reads the last member of each class first.
         for C in Alphabet loop
            declare
               End_Group : Boolean := True;
            begin
               for I in reverse
                 Write (C, False)
                 - Hist (C) (True, False)
                 .. Write (C, False) - 1
               loop
                  declare
                     V : constant Integer := SA (I);
                  begin
                     SA (I) := Mark (abs V, End_Group);
                     End_Group := V < 0;
                  end;
               end loop;
            end;
         end loop;
         declare
            Ordered : Slots (Pos'Range);
            Names   : Slots (1 .. N / 2)
            with Relaxed_Initialization;
            Classes : Natural := 0;
         begin
            for I in reverse Right_Base + 1 .. Right_Base + Right_Total loop
               declare
                  V     : constant Integer := SA (I);
                  P     : constant Positive := abs V - 1;
                  C     : constant Natural := Code (P);
                  LMS   : constant Boolean := T (P - 1) > T (P);
                  Value : Integer;
               begin
                  Group := Group + Boolean'Pos (V < 0);
                  Value := Mark (P, Stamp (C, LMS) /= Group);
                  Stamp (C, LMS) := Group;
                  SA (End_At (C, LMS)) := Value;
                  End_At (C, LMS) := End_At (C, LMS) - 1;
               end;
            end loop;
            for I in Ordered'Range loop
               declare
                  V : constant Integer := SA (I);
               begin
                  Names (abs V / 2) := Classes;
                  Classes := Classes + Boolean'Pos (V < 0);
                  Ordered (I) := V;
               end;
            end loop;
            if Classes = M then
               for V of Ordered loop
                  V := abs V;
               end loop;
            elsif Classes >= M / 3 then
               Refine (Pos, Names, Ordered);
            else
               declare
                  Reduced : constant Slots :=
                    [for I in Pos'Range => Names (Pos (I) / 2)];
               begin
                  Sort_Names (Reduced, Classes, SA (1 .. M));
                  for I in Ordered'Range loop
                     Ordered (I) := Pos (SA (I));
                  end loop;
               end;
            end if;
            declare
               Begin_Seed : Positive := 1;
               Fill       : Positive := 1;
            begin
               for C in Alphabet loop
                  declare
                     Count      : constant Natural :=
                       Hist (C) (False, True) + Boolean'Pos (C = Code (First));
                     First_Slot : constant Positive := Tail (C) - Count + 1;
                  begin
                     if Count > 0 then
                        SA (Fill .. First_Slot - 1) := [others => 0];
                        SA (First_Slot .. Tail (C)) :=
                          Ordered (Begin_Seed .. Begin_Seed + Count - 1);
                        Begin_Seed := Begin_Seed + Count;
                        Fill := Tail (C) + 1;
                     end if;
                  end;
               end loop;
               SA (Fill .. N) := [others => 0];
            end;
         end;
      end Order_LMS;
      Total : Natural := 0;
   begin
      if N <= 1 then
         SA := [others => 1];
         return;
      end if;
      for P in reverse 2 .. N loop
         Prev_L := Code (P - 1) + Boolean'Pos (Cur_L) > Code (P);
         Hist (Code (P)) (Cur_L, Prev_L) :=
           Hist (Code (P)) (Cur_L, Prev_L) + 1;
         SA (N - M) := P;
         M := M + Boolean'Pos (Prev_L and not Cur_L);
         Cur_L := Prev_L;
      end loop;
      for C in Alphabet loop
         Head (C) := Total + 1;
         Total :=
           Total
           + Hist (C) (True, True)
           + Hist (C) (True, False)
           + Hist (C) (False, True)
           + Hist (C) (False, False)
           + Boolean'Pos (C = Code (1));
         Tail (C) := Total;
      end loop;
      if M > 0 then
         declare
            Size : constant Natural := M;
            Pos  : constant Slots (1 .. Size) := SA (N - M + 1 .. N);
         begin
            Order_LMS (Pos);
         end;
      else
         SA := [others => 0];
      end if;
      declare
         type Bits is mod 2**32;
         Flag : constant Bits := 2**24;
         function Tag_Row (P : Positive; Skip : Boolean) return Integer
         is (Integer (Bits (P) or (Bits (Boolean'Pos (Skip)) * Flag)))
         with Inline;
      begin
         SA (Head (Code (N))) := Tag_Row (N, T (N - 1) < T (N));
         Head (Code (N)) := Head (Code (N)) + 1;
         for I in SA'Range loop
            declare
               V : constant Integer := SA (I);
            begin
               SA (I) := Integer (Bits (V) xor Flag);
               if V in 2 .. Integer (Flag) - 1 then
                  declare
                     P : constant Positive := V - 1;
                     C : constant Natural := Code (P);
                  begin
                     SA (Head (C)) :=
                       Tag_Row (P, T (Positive'Max (1, P - 1)) < T (P));
                     Head (C) := Head (C) + 1;
                  end;
               end if;
            end;
         end loop;
         for I in reverse SA'Range loop
            declare
               V : constant Integer := SA (I);
            begin
               SA (I) := Integer (Bits (V) and (Flag - 1));
               if V in 2 .. Integer (Flag) - 1 then
                  declare
                     P : constant Positive := V - 1;
                     C : constant Natural := Code (P);
                  begin
                     SA (Tail (C)) :=
                       Tag_Row (P, T (Positive'Max (1, P - 1)) > T (P));
                     Tail (C) := Tail (C) - 1;
                  end;
               end if;
            end;
         end loop;
      end;
   end Sort;
   procedure Sort_Int is new Sort (Integer, Slots);
   procedure Sort_Bytes is new Sort (Character, String);
   procedure Sort_Shorts is new Sort (Short_Symbol, Short_Text);
   procedure Sort_Names (T : Slots; K : Positive; SA : out Slots) is
   begin
      Sort_Int (T, K, SA);
   end Sort_Names;
   function Construct (S : String; Stops : Boundaries) return Positions is
      SA   : Slots (S'Range);
      Docs : Natural := 0;
      D    : Natural := 0;
   begin
      if Stops'Length = 0 then
         Sort_Bytes (S, 256, SA);
      else
         for B of Stops loop
            Docs := Docs + Boolean'Pos (B);
         end loop;
         if Docs <= 65536 - 256 then
            declare
               T : Short_Text (S'Range);
            begin
               for I in S'Range loop
                  if Stops (I) then
                     T (I) := Short_Symbol (D);
                     D := D + 1;
                  else
                     T (I) := Short_Symbol (Docs + Character'Pos (S (I)));
                  end if;
               end loop;
               Sort_Shorts (T, Docs + 256, SA);
            end;
         else
            declare
               T : Slots (S'Range);
            begin
               for I in S'Range loop
                  if Stops (I) then
                     T (I) := D;
                     D := D + 1;
                  else
                     T (I) := Docs + Character'Pos (S (I));
                  end if;
               end loop;
               Sort_Int (T, Docs + 256, SA);
            end;
         end if;
      end if;
      return [for I in SA'Range => SA (I)];
   end Construct;
end BWT_Induced.Suffixes.Fast;
