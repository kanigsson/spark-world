package body Transactions
  with SPARK_Mode
is
   procedure Yank (C : in out Clip; D : Document) is
   begin
      C.N := Integer'Min (D.N, Last (D.S)) + 1 - First (D.S);
      C.B (1 .. C.N) := Selected (D);
   end Yank;

   --  Shared publication for batches, recovery and the in-place
   --  single-edit fast path. All rejection checks precede this call.
   procedure New_Revision
     (W : in out Book; Grouped : Boolean; Original : Selection)
   with
     Pre  =>
       Valid (W)
       and W.Serial < Revision_Id'Last
       and (if not Grouped then Last (Original) <= W.Doc.N + 1),
     Post =>
       (Runtime => Valid (W) and Modified (W),
        Static  =>
          Committed (W'Old, W, Grouped, Original)
          and W.Register = W.Register'Old
          and W.Doc = (W.Doc'Old with delta Id => W.Serial))
   is
   begin
      if not Grouped then
         Push (W.Past, (W.Doc with delta S => Original), W.Serial);
      end if;
      W.Serial := W.Serial + 1;
      W.Doc.Id := W.Serial;
      W.Pending := True;
      W.Future.Size := 0;
   end New_Revision;

   procedure Apply_Batch
     (W      : in out Book;
      Base   : Revision_Id;
      Edits  : Splices.List;
      Data   : Wide_Wide_String;
      Result : out Outcome)
   is
      Original : constant Selection := W.Doc.S;
      Target   : Text;
      A        : Splices.Progress;
   begin
      if Base /= W.Doc.Id or else not Acceptable (Data) then
         Result := Rejected;
         return;
      end if;
      Splices.Prepare (W.Doc.B, W.Doc.N, W.Doc.S, Edits, Data, Target, A);
      Result := Batch_Effect (A, W.Serial);
      if Result = Edited then
         New_Revision (W, False, Original);
         W.Doc.B := Target;
         W.Doc.N := A.Written;
         W.Doc.S := A.Mapped;
      end if;
   end Apply_Batch;

   procedure Apply
     (W        : in out Book;
      Op       : Action;
      Input    : Wide_Wide_String;
      Grouped  : Boolean;
      Original : Selection;
      Result   : out Outcome)
   is
      Old      : constant Document := W.Doc
      with Ghost => Static;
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
         New_Revision (W, Grouped, Original);
         if Op in Change | Cut then
            Yank (W.Register, W.Doc);
         end if;
         Replace (W.Doc.B, W.Doc.N, R.From, R.Stop, Item, Accepted);
         pragma Assert (Accepted);
         pragma
           Assert
             (Static =>
                Replaced
                  (Old.B, W.Doc.B, Old.N, W.Doc.N, R.From, R.Stop, Item));
         Splices.Single
           (Old.B, W.Doc.B, Old.N, W.Doc.N, Old.S, R.From, R.Stop, Item);
      end if;
      W.Doc.S := After (Op, R.From, Item'Length, Extra);
   end Apply;

   procedure Restore (W : in out Book; Draft : Document) is
      Original : constant Selection := W.Doc.S;
   begin
      New_Revision (W, False, Original);
      W.Doc := (Draft with delta Id => W.Serial);
   end Restore;

   procedure Apply_And_Undo
     (W : in out Book; Edits : Splices.List; Data : Wide_Wide_String)
   is
      Original : constant Document := W.Doc;
      Result   : Outcome;
   begin
      Apply_Batch (W, Original.Id, Edits, Data, Result);
      if Result = Edited then
         pragma Assert (Matches (W.Past, Original));
         Travel (W.Past, W.Future, W.Doc, W.Serial);
         pragma Assert (W.Doc.S = Original.S and W.Doc.Id = Original.Id);
         pragma Assert (W.Doc.N = Original.N);
         pragma
           Assert
             (Slice (W.Doc.B, 1, W.Doc.N + 1)
                = Slice (Original.B, 1, Original.N + 1));
         pragma
           Assert (Slice (W.Doc.B, 1, W.Doc.N + 1) = Model (W.Doc.B, W.Doc.N));
         pragma
           Assert
             (Slice (Original.B, 1, Original.N + 1)
                = Model (Original.B, Original.N));
      end if;
   end Apply_And_Undo;
end Transactions;
