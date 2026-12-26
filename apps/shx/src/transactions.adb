package body Transactions
  with SPARK_Mode
is
   procedure Yank (C : in out Clip; D : Document) is
   begin
      C.N := Integer'Min (D.N, Last (D.S)) + 1 - First (D.S);
      C.B (1 .. C.N) := Selected (D);
   end Yank;

   procedure Apply
     (W        : in out Book;
      Op       : Action;
      Input    : Wide_Wide_String;
      Grouped  : Boolean;
      Original : Selection;
      Result   : out Outcome)
   is
      R        : constant Splice :=
        Plan (W.Doc.B, W.Doc.N, W.Doc.S, Op, Linewise (W.Register));
      Item     : constant Wide_Wide_String :=
        Payload (W.Doc, W.Register, R, Op, Input);
      Extra    : constant Boolean := Break_Before (W.Doc, Op, R, W.Register);
      Accepted : Boolean;
   begin
      Result := Effect (W.Doc.N, R, Item'Length);
      if Result = Rejected then
         return;
      end if;
      if Result = Edited then
         if not Grouped then
            Push (W.Past, (W.Doc with delta S => Original), W.Serial);
         end if;
         if Op in Change | Cut then
            Yank (W.Register, W.Doc);
         end if;
         Replace (W.Doc.B, W.Doc.N, R.From, R.Stop, Item, Accepted);
         pragma Assert (Accepted);
         W.Serial := W.Serial + 1;
         W.Doc.Id := W.Serial;
         W.Pending := True;
         W.Future.Size := 0;
      end if;
      W.Doc.S := After (Op, R.From, Item'Length, Extra);
   end Apply;

   procedure Restore (W : in out Book; Draft : Document) is
   begin
      Push (W.Past, W.Doc, W.Serial);
      W.Doc := Draft;
      W.Serial := W.Serial + 1;
      W.Doc.Id := W.Serial;
      W.Pending := True;
      W.Future.Size := 0;
   end Restore;
end Transactions;
