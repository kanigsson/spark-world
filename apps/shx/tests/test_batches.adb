with Test_Checks;     use Test_Checks;
with Editing;         use Editing;
with Editing.Splices; use Editing.Splices;
with History;         use History;
with Transactions;    use Transactions;

procedure Test_Batches is
   --  The two bounded history stacks are too large for the main stack.
   type Book_Access is access Book;
   Current : constant Book_Access := new Book;
   Before  : constant Book_Access := new Book;
   W       : Book renames Current.all;
   Result  : Outcome;
   procedure Expect (Value : Wide_Wide_String; S : Selection) is
   begin
      Check
        (Valid (W) and then Slice (W.Doc.B, 1, W.Doc.N + 1) = Value,
         "document contents");
      Check (W.Doc.S = S, "selection direction and positions");
   end Expect;

   procedure Preserved
     (Edits : List; Data : Wide_Wide_String; Expected : Outcome := Rejected) is
   begin
      Before.all := W;
      Apply_Batch (W, Before.Doc.Id, Edits, Data, Result);
      Check (Result = Expected and W = Before.all, "whole state preserved");
   end Preserved;

   procedure Undo is
   begin
      Travel (W.Past, W.Future, W.Doc, W.Serial);
   end Undo;
   procedure Redo is
   begin
      Travel (W.Future, W.Past, W.Doc, W.Serial);
   end Redo;
   --  Compare all ordered pairs of ranges on a three-character document
   --  with direct concatenation. Each replacement has length 0, 1 or 2.
   procedure Check_Pairs is
      Input  : constant Wide_Wide_String := "abc";
      Data   : constant Wide_Wide_String := "WXYZ";
      Target : Text;
      A      : Progress;

      procedure Compare (I, J, K, L : Position; X, Y : Length) is
         Expected : constant Wide_Wide_String :=
           Input (1 .. I - 1)
           & Data (1 .. X)
           & Input (J .. K - 1)
           & Data (X + 1 .. X + Y)
           & Input (L .. Input'Last);
         --  Map an original position by accumulating the net length
         --  changes of the ranges before it.
         function Mapped (P : Position) return Position is
            Delta_1 : constant Integer := X - (J - I);
            Delta_2 : constant Integer := Y - (L - K);
         begin
            if P < J then
               return Position'Min (P, I);
            elsif P < L then
               return Position'Min (P, K) + Delta_1;
            else
               return P + Delta_1 + Delta_2;
            end if;
         end Mapped;
      begin
         Prepare
           (W.Doc.B,
            Input'Length,
            (4, 2),
            [(I, J, X), (K, L, Y)],
            Data (1 .. X + Y),
            Target,
            A);
         Check
           (A.OK
            and then Slice (Target, 1, A.Written + 1) = Expected
            and then A.Mapped = (Mapped (4), Mapped (2)),
            "two simultaneous edits");
      end Compare;
   begin
      Load (W.Doc.B, Input);
      for I in 1 .. Input'Length + 1 loop
         for J in I .. Input'Length + 1 loop
            for K in J .. Input'Length + 1 loop
               for L in K .. Input'Length + 1 loop
                  for X in 0 .. 2 loop
                     for Y in 0 .. 2 loop
                        Compare (I, J, K, L, X, Y);
                     end loop;
                  end loop;
               end loop;
            end loop;
         end loop;
      end loop;
   end Check_Pairs;

   Base     : Revision_Id;
   Original : constant Wide_Wide_String := "abcdef";
   Edits    : constant List (5 .. 7) := [(2, 4, 2), (5, 6, 0), (7, 7, 1)];
   Data     : constant Wide_Wide_String (11 .. 13) := "XY!";
   Full     : constant Wide_Wide_String (1 .. Max) := [others => 'a'];
begin
   Start ("test_batches", Stop_On_Fail => True);
   Check_Pairs;
   Load (W.Doc.B, "ab" & LF & LF & "cd");
   Check
     (Line_Of (W.Doc.B, 3) = 1
      and Line_Of (W.Doc.B, 4) = 2
      and Line_Of (W.Doc.B, 7) = 3,
      "line numbers at LF and EOF");
   Check
     (Start (W.Doc.B, 6) = 5 and Finish (W.Doc.B, 6, 4) = 4, "line bounds");
   Load (W.Doc.B, Original);
   W.Doc.N := Original'Length;
   W.Doc.S := (7, 3);
   W.Register.N := 1;
   W.Register.B (1) := '!';
   Apply_Batch (W, 0, Edits, Data, Result);
   Check
     (Result = Edited
      and W.Doc.Id = 1
      and W.Serial = 1
      and W.Pending
      and Modified (W)
      and W.Past.Size = 1
      and W.Future.Size = 0
      and W.Register.B (1) = '!',
      "single commit");
   Expect ("aXYdf!", (7, 2));
   Undo;
   Expect (Original, (7, 3));
   Check
     (not Modified (W) and W.Serial = 1 and W.Future.Size = 1,
      "undo to saved content");
   --  Each refusal must preserve an existing redo and register.
   Before.all := W;
   Apply_Batch (W, 1, Edits, Data, Result);
   Check (Result = Rejected and W = Before.all, "stale revision");
   Preserved ([], "", Unchanged);
   Preserved ([(2, 2, 0), (7, 7, 0)], "", Unchanged);
   Preserved ([(1, 4, 1), (3, 5, 1)], "AB");
   Preserved ([(3, 3, 1), (2, 2, 1)], "AB");
   Preserved ([(2, 3, 1), (4, 2, 0)], "A");
   Preserved ([(2, 3, 1), (7, 8, 0)], "A");
   Preserved ([(2, 3, 1), (2, 2, 1)], "AX");
   Preserved ([(2, 3, 1), (6, 6, 2)], "AX");
   Preserved ([(2, 3, 1)], "AX");
   Preserved ([], "A");
   for C of
     Wide_Wide_String'
       [Wide_Wide_Character'Val (0),
        Wide_Wide_Character'Val (13),
        Wide_Wide_Character'Val (16#D800#),
        Wide_Wide_Character'Val (16#110000#)]
   loop
      Preserved ([(2, 2, 1)], [1 => C]);
   end loop;
   Redo;
   Expect ("aXYdf!", (7, 2));
   Undo;
   Apply_Batch
     (W, 0, [(3, 3, 1), (3, 3, 2), (3, 4, 1), (4, 6, 0)], "123X", Result);
   Expect ("ab123Xf", (8, 6));
   Check
     (Result = Edited
      and W.Future.Size = 0
      and W.Doc.Id = 2
      and W.Past.Size = 1,
      "branch clears redo");
   Undo;
   Expect (Original, (7, 3));
   Apply_Batch (W, 0, [(1, 7, 0)], "", Result);
   Expect ("", (1, 1));
   Base := W.Doc.Id;
   Apply_Batch
     (W,
      Base,
      [(1, 1, 1), (1, 1, 1)],
      [Wide_Wide_Character'Val (16#1F642#), LF],
      Result);
   Expect ([Wide_Wide_Character'Val (16#1F642#), LF], (3, 3));
   Undo;
   Expect ("", (1, 1));

   --  At full capacity either sequential order would overflow on one of
   --  these batches. Both simultaneous replacements fit.
   Base := W.Doc.Id;
   Apply_Batch (W, Base, [(1, 1, Max)], Full, Result);
   Expect (Full, (Max + 1, Max + 1));
   Preserved ([(1, 2, 0), (Max + 1, Max + 1, 2)], "xy");
   Base := W.Doc.Id;
   Apply_Batch (W, Base, [(1, 1, 1), (Max, Max + 1, 0)], "z", Result);
   Check
     (Result = Edited and W.Doc.N = Max and Element (W.Doc.B, 1) = 'z',
      "early insertion");
   Base := W.Doc.Id;
   Apply_Batch (W, Base, [(1, 2, 0), (Max + 1, Max + 1, 1)], "a", Result);
   Expect (Full, (Max + 1, Max + 1));
   W.Serial := Revision_Id'Last;
   Preserved ([(1, 2, 0)], "");
   Report;
end Test_Batches;
