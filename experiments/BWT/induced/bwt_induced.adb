--  Circular SA-IS, following Bannai, Karkkainen, Koppl and Piatkowski,
--  https://arxiv.org/abs/1911.06985. Adapted from Marcin Piatkowski's
--  MIT-licensed bbwt implementation (revision 4f7af763); see LICENSE.bbwt.

package body BWT_Induced
  with SPARK_Mode
is
   type Numbers is array (Positive range <>) of Natural;
   type Flags is array (Positive range <>) of Boolean with Pack;

   procedure Sort_Integers
     (Text : Numbers; Ends : Numbers; Alphabet : Positive; SA : out Numbers);

   --  Ends is zero except at factor starts, where it gives the last index.
   --  Recursive factors are inherited from the original factorization;
   --  they must not be refactorized after naming LMS substrings.
   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
   procedure Sort
     (Text : Symbols; Ends : Numbers; Alphabet : Positive; SA : out Numbers);

   procedure Sort
     (Text : Symbols; Ends : Numbers; Alphabet : Positive; SA : out Numbers)
   is
      N       : constant Natural := Text'Length;
      Starts  : Flags (1 .. N) := (others => False);
      S_Type  : Flags (1 .. N) := (others => False);
      Special : Flags (1 .. N) := (others => False);
      Bounds  : Numbers (1 .. Alphabet + 1) := (others => 0);
      Cursor  : Numbers (1 .. Alphabet + 1);
      Names   : Numbers (1 .. N) := (others => 0);
      M       : Natural := 0;
      Labels  : Natural := 0;

      function LMS (P : Positive) return Boolean
      is (Starts (P)
          or else (P > 1 and then S_Type (P) and then not S_Type (P - 1)));

      --  Inject constant factors when the scan reaches their bucket head.
      --  This also handles length-one factors at every recursion depth.
      procedure Induce is
         Special_Pos : Natural := N;
         P           : Natural;
      begin
         Cursor := Bounds;
         while Special_Pos > 0 and then not Special (Special_Pos) loop
            Special_Pos := Special_Pos - 1;
         end loop;
         for I in 1 .. N loop
            while Special_Pos > 0
              and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1) = I
            loop
               P := Ends (Special_Pos);
               SA (Cursor (Symbol'Pos (Text (P)) + 1)) := P;
               Cursor (Symbol'Pos (Text (P)) + 1) :=
                 Cursor (Symbol'Pos (Text (P)) + 1) + 1;
               Special_Pos := Special_Pos - 1;
               while Special_Pos > 0 and then not Special (Special_Pos) loop
                  Special_Pos := Special_Pos - 1;
               end loop;
            end loop;
            P := SA (I);
            if P /= 0 then
               P := (if Starts (P) then Ends (P) else P - 1);
               if not S_Type (P) then
                  SA (Cursor (Symbol'Pos (Text (P)) + 1)) := P;
                  Cursor (Symbol'Pos (Text (P)) + 1) :=
                    Cursor (Symbol'Pos (Text (P)) + 1) + 1;
               end if;
            end if;
         end loop;
         Cursor := Bounds;
         for I in reverse 1 .. N loop
            P := SA (I);
            if P /= 0 and then not Starts (P) then
               P := P - 1;
               if S_Type (P) then
                  Cursor (Symbol'Pos (Text (P)) + 2) :=
                    Cursor (Symbol'Pos (Text (P)) + 2) - 1;
                  SA (Cursor (Symbol'Pos (Text (P)) + 2)) := P;
               end if;
            end if;
         end loop;
      end Induce;
   begin
      if N = 0 then
         SA := (others => 0);
         return;
      end if;
      --  Classify within each cycle; the last position is L unless the
      --  cycle is a singleton. The first position is always an LMS seed.
      declare
         First : Positive := 1;
      begin
         while First <= N loop
            declare
               Last            : constant Positive := Ends (First);
               Constant_Factor : Boolean := True;
               Next            : Positive := Last + 1;
            begin
               Starts (First) := True;
               S_Type (First) := True;
               for P in reverse First .. Last - 1 loop
                  if Text (P) < Text (P + 1)
                    or else (Text (P) = Text (P + 1) and then S_Type (P + 1))
                  then
                     S_Type (P) := True;
                  end if;
                  Constant_Factor :=
                    Constant_Factor and then Text (P) = Text (Last);
               end loop;
               Special (First) := Constant_Factor;
               if not Constant_Factor then
                  for P in reverse First .. Last loop
                     if LMS (P) then
                        Names (P) := Next - P;
                        Next := P;
                     end if;
                  end loop;
               end if;
               First := Last + 1;
            end;
         end loop;
      end;
      for C of Text loop
         Bounds (Symbol'Pos (C) + 2) := Bounds (Symbol'Pos (C) + 2) + 1;
      end loop;
      Bounds (1) := 1;
      for C in 2 .. Alphabet + 1 loop
         Bounds (C) := Bounds (C) + Bounds (C - 1);
      end loop;
      SA := (others => 0);
      Cursor := Bounds;
      for P in 1 .. N loop
         if Names (P) /= 0 then
            Cursor (Symbol'Pos (Text (P)) + 2) :=
              Cursor (Symbol'Pos (Text (P)) + 2) - 1;
            SA (Cursor (Symbol'Pos (Text (P)) + 2)) := P;
         end if;
      end loop;
      Induce;

      --  Compact the LMS order. Lengths in Names are replaced with ranks.
      for I in 1 .. N loop
         if SA (I) /= 0 and then LMS (SA (I)) and then not Special (SA (I))
         then
            M := M + 1;
            SA (M) := SA (I);
         end if;
      end loop;
      --  Nonconstant factors have no adjacent LMS positions. Constant
      --  factors are omitted, so recursion reduces the length by at least half.
      pragma Assert (M <= N / 2);
      declare
         Previous        : Natural := 0;
         Previous_Length : Natural := 0;
         Different       : Boolean;
      begin
         for I in 1 .. M loop
            declare
               P      : constant Positive := SA (I);
               Length : constant Positive := Names (P);
            begin
               Different := Length /= Previous_Length;
               if not Different then
                  for J in 0 .. Length - 1 loop
                     if Text (P + J) /= Text (Previous + J) then
                        Different := True;
                        exit;
                     end if;
                  end loop;
               end if;
               if Different then
                  Labels := Labels + 1;
                  Previous := P;
                  Previous_Length := Length;
               end if;
               Names (P) := Labels;
            end;
         end loop;
      end;
      pragma Assert (if M > 0 then Labels in 1 .. M);
      if Labels < M then
         declare
            Reduced_Length : constant Natural := M;
            Reduced        : Numbers (1 .. Reduced_Length);
            Reduced_Ends   : Numbers (1 .. Reduced_Length) := (others => 0);
            Positions      : Numbers (1 .. Reduced_Length);
            Order          : Numbers (1 .. Reduced_Length);
            Out_Pos        : Natural := 0;
            Factor_Start   : Positive := 1;
         begin
            for P in 1 .. N loop
               if Names (P) /= 0 then
                  if Starts (P) then
                     if Out_Pos /= 0 then
                        Reduced_Ends (Factor_Start) := Out_Pos;
                     end if;
                     Factor_Start := Out_Pos + 1;
                  end if;
                  Out_Pos := Out_Pos + 1;
                  Positions (Out_Pos) := P;
                  Reduced (Out_Pos) := Names (P) - 1;
               end if;
            end loop;
            pragma Assert (Out_Pos = M);
            Reduced_Ends (Factor_Start) := M;
            Sort_Integers (Reduced, Reduced_Ends, Labels, Order);
            for I in 1 .. M loop
               SA (I) := Positions (Order (I));
            end loop;
         end;
      end if;
      for I in M + 1 .. N loop
         SA (I) := 0;
      end loop;
      Cursor := Bounds;
      for I in reverse 1 .. M loop
         declare
            P : constant Positive := SA (I);
         begin
            SA (I) := 0;
            Cursor (Symbol'Pos (Text (P)) + 2) :=
              Cursor (Symbol'Pos (Text (P)) + 2) - 1;
            SA (Cursor (Symbol'Pos (Text (P)) + 2)) := P;
         end;
      end loop;
      Induce;
      pragma Assert (for all P of SA => P in 1 .. N);
   end Sort;

   procedure Sort_Numbers is new Sort (Natural, Numbers);
   procedure Sort_Bytes is new Sort (Character, String);

   procedure Sort_Integers
     (Text : Numbers; Ends : Numbers; Alphabet : Positive; SA : out Numbers) is
   begin
      Sort_Numbers (Text, Ends, Alphabet, SA);
   end Sort_Integers;

   function Encode (S : String) return String is
      N      : constant Natural := S'Length;
      Ends   : Numbers (1 .. N) := (others => 0);
      SA     : Numbers (1 .. N);
      Result : String (1 .. N);
      I      : Positive := 1;
      J, K   : Positive;
   begin
      --  Duval's factorization, stored as boundaries instead of one
      --  12-byte rotation descriptor per input position.
      while I <= N loop
         J := I + 1;
         K := I;
         while J <= N and then S (K) <= S (J) loop
            if S (K) < S (J) then
               K := I;
            else
               K := K + 1;
            end if;
            J := J + 1;
         end loop;
         declare
            Length : constant Positive := J - K;
         begin
            while I <= K loop
               Ends (I) := I + Length - 1;
               I := I + Length;
            end loop;
         end;
      end loop;
      Sort_Bytes (S, Ends, 256, SA);
      for P in 1 .. N loop
         declare
            Q : constant Positive := SA (P);
         begin
            Result (P) := S (if Ends (Q) /= 0 then Ends (Q) else Q - 1);
         end;
      end loop;
      return Result;
   end Encode;
end BWT_Induced;
