with Editing.Splices;
with Editing;  use Editing;
with History;  use History;
with Commands; use Commands;

package Transactions
  with SPARK_Mode, Always_Terminates
is
   type Clip is record
      B : Wide_Wide_String (1 .. Max) := [others => ' '];
      N : Length := 0;
   end record;
   type Book is record
      Doc           : Document;
      Past, Future  : Stack;
      Register      : Clip;
      Saved, Serial : Revision_Id := 0;
      Pending       : Boolean := False;
   end record;
   function Valid (W : Book) return Boolean
   is (Valid (W.Doc)
       and W.Doc.Id <= W.Serial
       and W.Saved <= W.Serial
       and Valid (W.Past, W.Serial)
       and Valid (W.Future, W.Serial));
   function Modified (W : Book) return Boolean
   is (W.Saved /= W.Doc.Id);
   function Linewise (C : Clip) return Boolean
   is (C.N > 0 and then C.B (C.N) = LF);
   function Break_Before
     (D : Document; Op : Action; R : Splice; C : Clip) return Boolean
   is (Op = Paste_After
       and then Linewise (C)
       and then R.From > D.N
       and then D.N > 0
       and then Element (D.B, D.N) /= LF);

   function Selected (D : Document) return Wide_Wide_String
   is (Slice (D.B, First (D.S), Integer'Min (D.N, Last (D.S)) + 1))
   with Pre => Valid (D);

   procedure Yank (C : in out Clip; D : Document)
   with Pre => Valid (D), Post => C.B (1 .. C.N) = Selected (D);

   --  The command payload is a value, computed before modifying the
   --  document or the register. Input is the typed scalar or pasted block.
   function Payload
     (D     : Document;
      C     : Clip;
      R     : Splice;
      Op    : Action;
      Input : Wide_Wide_String) return Wide_Wide_String
   is (case Op is
         when Open_Above                 =>
           Slice (D.B, R.Indent_From, R.Indent_From + R.Indent_Count) & LF,
         when Open_Below | New_Line      =>
           LF & Slice (D.B, R.Indent_From, R.Indent_From + R.Indent_Count),
         when Paste_Before | Paste_After =>
           (if Break_Before (D, Op, R, C)
            then LF & C.B (1 .. C.N)
            else C.B (1 .. C.N)),
         when Substitute                 =>
           [1 .. R.Stop - R.From => Input (Input'First)],
         when Type_Char                  => Input,
         when others                     => "")
   with
     Pre  =>
       R.From <= R.Stop
       and R.Indent_From + R.Indent_Count <= Max + 1
       and Input'Length <= Max
       and (if Op = Substitute then Input'Length = 1),
     Post =>
       Payload'Result'Length <= Max + 1
       and (if Op = Open_Above then Payload'Result'Length >= 1)
       and (if Break_Before (D, Op, R, C) then Payload'Result'Length >= 2);

   type Outcome is (Rejected, Unchanged, Edited);
   function Effect (N : Length; R : Splice; Size : Natural) return Outcome
   is (if Size > Max - (N - (R.Stop - R.From))
       then Rejected
       elsif R.From = R.Stop and Size = 0
       then Unchanged
       else Edited);

   --  A public batch is one stand-alone undo group. Base identifies the
   --  current content, not the cursor or an asynchronous session.
   function Acceptable (Data : Wide_Wide_String) return Boolean
   is (Data'Length <= Max
       and then (for all C of Data =>
                   Wide_Wide_Character'Pos (C) in 1 .. 16#10_FFFF#
                   and Wide_Wide_Character'Pos (C)
                       not in 13 | 16#D800# .. 16#DFFF#));

   function Batch_Effect
     (A : Splices.Progress; Serial : Revision_Id) return Outcome
   is (if not A.OK
       then Rejected
       elsif not A.Changed
       then Unchanged
       elsif Serial = Revision_Id'Last
       then Rejected
       else Edited);

   function Committed
     (Old, W : Book; Grouped : Boolean; Original : Selection) return Boolean
   is (Old.Serial < Revision_Id'Last
       and then W.Serial = Old.Serial + 1
       and then W.Doc.Id = W.Serial
       and then W.Saved = Old.Saved
       and then W.Pending
       and then W.Future.Size = 0
       and then (if Grouped
                 then W.Past = Old.Past
                 else
                   Pushed
                     (Old.Past, W.Past, (Old.Doc with delta S => Original))))
   with Ghost => Static;

   function Batch_Applied
     (Old, W : Book;
      Base   : Revision_Id;
      Edits  : Splices.List;
      Data   : Wide_Wide_String;
      Result : Outcome) return Boolean
   is (if Base /= Old.Doc.Id or else not Acceptable (Data)
       then Result = Rejected and W = Old
       else
         (declare
            A : constant Splices.Progress :=
              Splices.Fold
                (Edits, Old.Doc.N, Old.Doc.S, Data'Length, Edits'Length + 1);
          begin
            Result = Batch_Effect (A, Old.Serial)
            and then (if Result /= Edited
                      then W = Old
                      else
                        Committed (Old, W, False, Old.Doc.S)
                        and then W.Register = Old.Register
                        and then W.Doc.N = A.Written
                        and then W.Doc.S = A.Mapped
                        and then Splices.Exact
                                   (Model (Old.Doc.B, Old.Doc.N),
                                    Data,
                                    Model (W.Doc.B, W.Doc.N),
                                    Edits,
                                    Old.Doc.S,
                                    Edits'Length + 1))))
   with Ghost => Static;

   procedure Apply_Batch
     (W      : in out Book;
      Base   : Revision_Id;
      Edits  : Splices.List;
      Data   : Wide_Wide_String;
      Result : out Outcome)
   with
     Pre  => Valid (W),
     Post =>
       (Runtime => Valid (W) and (if Result = Edited then Modified (W)),
        Static  => Batch_Applied (W'Old, W, Base, Edits, Data, Result));

   --  Round-trip theorem using the actual batch and history operations.
   --  Undo restores the original content ID, not the allocation counter.
   procedure Apply_And_Undo
     (W : in out Book; Edits : Splices.List; Data : Wide_Wide_String)
   with
     Ghost => Static,
     Pre   => Valid (W),
     Post  =>
       Valid (W)
       and W.Doc.S = W.Doc.S'Old
       and W.Doc.Id = W.Doc.Id'Old
       and W.Doc.N = W.Doc.N'Old
       and Model (W.Doc.B, W.Doc.N) = Model (W.Doc.B'Old, W.Doc.N'Old)
       and W.Register = W.Register'Old
       and W.Saved = W.Saved'Old;

   --  A new revision commits a single replacement, clears redo and
   --  saves exactly one pre-edit document per group.
   function Applied
     (Old, W   : Book;
      Op       : Action;
      R        : Splice;
      Item     : Wide_Wide_String;
      Grouped  : Boolean;
      Original : Selection;
      Result   : Outcome) return Boolean
   is (Result = Effect (Old.Doc.N, R, Item'Length)
       and then (if Result = Rejected
                 then W = Old
                 else
                   (if Result = Edited
                    then
                      Replaced
                        (Old.Doc.B,
                         W.Doc.B,
                         Old.Doc.N,
                         W.Doc.N,
                         R.From,
                         R.Stop,
                         Item))
                   and then W.Doc.S
                            = After
                                (Op,
                                 R.From,
                                 Item'Length,
                                 Break_Before (Old.Doc, Op, R, Old.Register))
                   and then (if Result = Unchanged
                             then
                               W
                               = (Old
                                  with delta
                                    Doc => (Old.Doc with delta S => W.Doc.S))
                             else
                               Committed (Old, W, Grouped, Original)
                               and (if Op in Change | Cut
                                    then
                                      W.Register.B (1 .. W.Register.N)
                                      = Selected (Old.Doc)
                                    else W.Register = Old.Register))))
   with
     Ghost => Static,
     Pre   =>
       Valid (Old)
       and Old.Serial < Revision_Id'Last
       and R.From <= R.Stop
       and R.Stop <= Old.Doc.N + 1
       and Item'Length <= Max + 1
       and (if Op = Open_Above then Item'Length >= 1)
       and (if Break_Before (Old.Doc, Op, R, Old.Register)
            then Item'Length >= 2);

   procedure Apply
     (W        : in out Book;
      Op       : Action;
      Input    : Wide_Wide_String;
      Grouped  : Boolean;
      Original : Selection;
      Result   : out Outcome)
   with
     Pre  =>
       Valid (W)
       and W.Serial < Revision_Id'Last
       and Input'Length <= Max
       and (if Op = Substitute then Input'Length = 1)
       and (if not Grouped then Last (Original) <= W.Doc.N + 1),
     Post =>
       (Runtime => Valid (W) and (if Result = Edited then Modified (W)),
        Static  =>
          (declare
             R : constant Splice :=
               Plan
                 (W.Doc.B'Old,
                  W.Doc.N'Old,
                  W.Doc.S'Old,
                  Op,
                  Linewise (W.Register'Old));
           begin
             Applied
               (W'Old,
                W,
                Op,
                R,
                Payload (W.Doc'Old, W.Register'Old, R, Op, Input),
                Grouped,
                Original,
                Result)));

   procedure Restore (W : in out Book; Draft : Document)
   with
     Pre  => Valid (W) and Valid (Draft) and W.Serial < Revision_Id'Last,
     Post =>
       (Runtime => Valid (W) and Modified (W),
        Static  =>
          W.Serial = W.Serial'Old + 1
          and W.Doc = (Draft with delta Id => W.Serial)
          and W.Pending
          and W.Saved = W.Saved'Old
          and W.Register = W.Register'Old
          and W.Future.Size = 0
          and Pushed (W.Past'Old, W.Past, W.Doc'Old));
end Transactions;
