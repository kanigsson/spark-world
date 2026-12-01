with Ada.Command_Line;
with Ada.Containers.Generic_Array_Sort;
with BWT_Induced.Suffixes; use BWT_Induced.Suffixes;
with Test_Checks;          use Test_Checks;

procedure Test_Suffixes is
   use type Positions;
   Contracts : constant Boolean := Ada.Command_Line.Argument_Count > 0;

   procedure Compare (S : String; Stops : Boundaries := No_Boundaries) is
      function Word (P : Positive) return String is
         Last : Natural := P - 1;
      begin
         while Last < S'Last
           and then (Stops'Length = 0 or else not Stops (Last + 1))
         loop
            Last := Last + 1;
         end loop;
         return S (P .. Last);
      end Word;

      function Less (A, B : Positive) return Boolean
      is (Word (A) < Word (B) or else (Word (A) = Word (B) and then A < B));
      procedure Sort is new
        Ada.Containers.Generic_Array_Sort
          (Positive,
           Positive,
           Positions,
           Less);
      Expected : Positions (S'Range);
      SA       : constant Positions :=
        (if Stops'Length = 0
         then Suffix_Array (S)
         else Generalized_Suffix_Array (S, Stops));
      PL       : constant Lengths := Permuted_LCP (S, SA, Stops);
      L        : constant Lengths := LCP (PL, SA);
   begin
      for I in Expected'Range loop
         Expected (I) := I;
      end loop;
      Sort (Expected);
      Check (Expected = SA, "finite suffix order");
      for R in SA'Range loop
         declare
            A : constant String := Word (SA (R));
            B : constant String := (if R = 1 then "" else Word (SA (R - 1)));
            H : Natural := 0;
         begin
            while H < Natural'Min (A'Length, B'Length)
              and then A (A'First + H) = B (B'First + H)
            loop
               H := H + 1;
            end loop;
            Check (L (R) = H, "LCP in suffix order");
            Check (PL (SA (R)) = H, "PLCP in text order");
         end;
      end loop;
   end Compare;

   procedure Enumerate
     (S : in out String; Stops : in out Boundaries; P : Positive) is
   begin
      if P > S'Last then
         if S'Length = 0 or else Stops (S'Last) then
            Compare (S, Stops);
         end if;
         if (for all Stop of Stops => not Stop) then
            Compare (S);
         end if;
         return;
      end if;
      Stops (P) := True;
      S (P) := 'X';
      Enumerate (S, Stops, P + 1);
      Stops (P) := False;
      for C of String'(Character'Val (0) & Character'Val (255)) loop
         S (P) := C;
         Enumerate (S, Stops, P + 1);
      end loop;
   end Enumerate;
begin
   Start ("Suffix arrays and common prefixes", Stop_On_Fail => True);
   Check (Suffix_Array ("banana") = [6, 4, 2, 1, 5, 3], "banana SA");
   Check
     (Permuted_LCP ("banana", [6, 4, 2, 1, 5, 3]) = [0, 3, 2, 1, 0, 0],
      "banana PLCP");
   Compare ("banana");
   Compare ("abababa");
   Compare
     ("abaXabaX", [False, False, False, True, False, False, False, True]);
   for N in 0 .. (if Contracts then 2 else 8) loop
      declare
         S     : String (1 .. N);
         Stops : Boundaries (S'Range);
      begin
         Enumerate (S, Stops, 1);
      end;
   end loop;
   if not Contracts then
      declare
         S : String (1 .. 512);
      begin
         for I in S'Range loop
            S (I) := Character'Val ((I - 1) mod 256);
         end loop;
         Compare (S);
      end;
   end if;
   Report;
end Test_Suffixes;
