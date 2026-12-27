with Sequence_Comparisons;
with Test_Checks; use Test_Checks;

procedure Test_Comparisons is
   type Token is record
      Letter : Character;
      Quoted : Boolean;
   end record;
   function Hash (Value : Token) return Natural
   is (Boolean'Pos (Value.Quoted));
   package D is new Sequence_Comparisons (Token, (' ', False), Hash);
   use D.Edits;
   A     : constant Sequence := [('a', False), (' ', False), ('a', True)];
   B     : constant Sequence := [('a', True), (' ', False), ('a', True)];
   High  : constant Sequence (Positive'Last - 2 .. Positive'Last) := A;
   S     : Script (1 .. A'Length + B'Length);
   Pairs : Matches (1 .. 3);
   Last  : Natural;
begin
   Start ("sequence comparisons", Stop_On_Fail => True);
   declare
      use D.Shortest;
   begin
      Check (Adaptive_Depth (500, 500) = 256);
      Check (Adaptive_Depth (2_000, 2_000) = 1_000);
      Check (Adaptive_Depth (2_000, 2_001) = 999);
      Check (Adaptive_Depth (Max_Length, Max_Length) = 2_046);
      Check (Adaptive_Depth (Max_Length, 0) = 0);
      --  A large length gap allows a much narrower traceback rectangle.
      Check (Adaptive_Depth (10_000, 14_096) = 4_096);
      Check (Adaptive_Depth (14_096, 10_000) = 4_096);
      Check (Adaptive_Depth (10_000, 14_097) = 0);
   end;
   declare
      Items : constant Sequence :=
        [('a', False), ('b', False), ('a', False), ('a', True)];
      Id    : D.Classes.Numbers (Items'Range);
   begin
      D.Classes.Classify (Items, Id);
      Check
        (Id (1) = Id (3)
         and then Id (1) /= Id (2)
         and then Id (1) /= Id (4)
         and then Id (2) /= Id (4));
   end;
   declare
      use D.Correspondence;
      Map      : Table (1 .. 3, 0 .. 3);
      Cut      : Choices (0 .. 3);
      Distance : Natural;
   begin
      Analyze_All (High, High, Map, Distance);
      for I in 1 .. 3 loop
         Read_Row (Map, I, Cut);
         Check
           (Distance = 0
            and then Classify (Cut) = Forced
            and then Cut (I).Keep);
      end loop;
      Analyze (High, High, 3, Cut, Distance);
      Check
        (Distance = 0 and then Classify (Cut) = Forced and then Cut (3).Keep);
   end;
   D.Shortest.Myers (A, B, S, Last);
   Check (Apply (S (1 .. Last), A) = B and then Edit_Cost (S (1 .. Last)) = 2);
   D.LCS.Hirschberg (High, B, Pairs, Last);
   Check (Last = 2 and then Common (High, B, Pairs (1 .. Last), 0, 0, 3, 3));
   Check (D.Distances.Reference (High, B, D.Distances.Levenshtein) = 1);
   Check
     (D.Distances.Ukkonen (High, B, 0) = 1
      and then D.Distances.Ukkonen (High, B, 1) = 1);
   declare
      Pattern : constant D.Bit_Vectors.Pattern := D.Bit_Vectors.Compile (High);
      Empty   : constant Sequence (12 .. 4) := [];
   begin
      Check (D.Bit_Vectors.Distance (Pattern, B) = 1);
      Check (D.Bit_Vectors.Distance (Pattern, High) = 0);
      Check (D.Bit_Vectors.Distance (D.Bit_Vectors.Compile (Empty), High) = 3);
   end;
   for Kind in D.Anchors.Style loop
      D.Readable.Diff (A, B, Kind, S, Last);
      Check
        (Apply (S (1 .. Last), A) = B and then Edit_Cost (S (1 .. Last)) = 2);
   end loop;
   declare
      Path    : D.Alignments.Moves (1 .. 6);
      Summary : D.Alignments.Alignment;
   begin
      D.Alignments.Align
        (High, B, D.Alignments.Needleman_Wunsch, (2, -1, 1), Path, Summary);
      Check (Summary.Value = 3);
      D.Alignments.Align
        (High, B, D.Alignments.Smith_Waterman, (2, -1, 1), Path, Summary);
      Check
        (Summary.Value = 4
         and then Summary.Start.X = 1
         and then Summary.Start.Y = 1);
   end;
   Report;
end Test_Comparisons;
