with Ada.Command_Line;
with Ada.Text_IO;              use Ada.Text_IO;
with Character_Bands;
with Character_Shortest_Scripts;
with Character_Diffs;          use Character_Diffs;
with Character_Correspondence; use Character_Correspondence;
with Test_Checks;              use Test_Checks;

procedure Test_Correspondence is
   Trace : constant Boolean :=
     Ada.Command_Line.Argument_Count > 0
     and then Ada.Command_Line.Argument (1) = "--trace";

   function Word (N, Code : Natural) return Sequence is
      Result : Sequence (7 .. 6 + N);
   begin
      for I in 1 .. N loop
         Result (6 + I) := (if Code / 2**(I - 1) mod 2 = 0 then 'a' else 'b');
      end loop;
      return Result;
   end Word;

   procedure Compare
     (A, B : Sequence; X : Positive; Map : Table; Distance : Natural)
   is
      Cut, Expected : Choices (0 .. B'Length);
      Row           : Choices (0 .. B'Length);
      Cost          : Natural;
      Best          : Natural := Natural'Last;
      Keeps         : Natural := 0;
      Can_Delete    : Boolean := False;

      --  Enumerate complete scripts. Remember only the edit consuming X.
      procedure Visit (I, J, D, Column : Natural; Retain : Boolean) is
      begin
         if I = A'Length and then J = B'Length then
            if D < Best then
               Best := D;
               Expected := [others => (False, False)];
            end if;
            if D = Best then
               if Retain then
                  Expected (Column).Keep := True;
               else
                  Expected (Column).Delete := True;
               end if;
            end if;
            return;
         end if;
         if J < B'Length then
            Visit (I, J + 1, D + 1, Column, Retain);
         end if;
         if I < A'Length then
            Visit (I + 1, J, D + 1, (if I + 1 = X then J else Column), Retain);
            if J < B'Length and then A (A'First + I) = B (B'First + J) then
               Visit
                 (I + 1,
                  J + 1,
                  D,
                  (if I + 1 = X then J + 1 else Column),
                  Retain or I + 1 = X);
            end if;
         end if;
      end Visit;
   begin
      Analyze (A, B, X, Cut, Cost);
      Read_Row (Map, X, Row);
      Check (Row = Cut and then Distance = Cost);
      Visit (0, 0, 0, 0, False);
      Check (Cost = Best and then Cut = Expected);
      for E of Expected loop
         Keeps := Keeps + Boolean'Pos (E.Keep);
         Can_Delete := Can_Delete or E.Delete;
      end loop;
      Check
        (Classify (Cut)
         = (if Keeps = 0
            then Deleted
            elsif Can_Delete
            then Optional
            elsif Keeps = 1
            then Forced
            else Ambiguous));
      if Trace then
         Put (String (A) & "/" & String (B) & X'Image & Distance'Image);
         for E of Row loop
            Put
              ((if E.Delete then 'D' else '-')
               & (if E.Keep then 'K' else '-'));
         end loop;
         New_Line;
      end if;
   end Compare;

   procedure Compare_All (A, B : Sequence) is
      Map      : Table (1 .. A'Length, 0 .. B'Length);
      Distance : Natural;
      Found    : Boolean;
      P, Q     : Character_Diffs.Count;
   begin
      Analyze_All (A, B, Map, Distance);
      if Distance > 0 then
         Character_Shortest_Scripts.Probe (A, B, Distance - 1, Found, P, Q);
         Check (not Found);
      end if;
      Character_Shortest_Scripts.Probe (A, B, Distance, Found, P, Q);
      Check
        (Found and then P + Q = Distance and then A'Length - P = B'Length - Q);
      declare
         Narrow : Character_Bands.Band (0 .. A'Length, -P .. Q);
      begin
         Character_Bands.Analyze_Band (A, B, Narrow);
         for I in 1 .. A'Length loop
            for J in 0 .. B'Length loop
               Check (Character_Bands.Get (Narrow, I, J) = Map (I, J));
            end loop;
         end loop;
      end;
      if A'Length = 0 then
         Check (Distance = B'Length);
      end if;
      for X in 1 .. A'Length loop
         Compare (A, B, X, Map, Distance);
      end loop;
   end Compare_All;
begin
   Start ("line correspondence", Stop_On_Fail => True);
   Check
     (Table'Component_Size = 2
      and then Character_Bands.Band'Component_Size = 16);
   for M in 0 .. 4 loop
      for N in 0 .. 4 loop
         for I in 0 .. 2**M - 1 loop
            for J in 0 .. 2**N - 1 loop
               Compare_All (Word (M, I), Word (N, J));
            end loop;
         end loop;
      end loop;
   end loop;
   if not Trace then
      Report;
   end if;
end Test_Correspondence;
