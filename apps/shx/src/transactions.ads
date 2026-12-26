with Editing;  use Editing;
with History;  use History;
with Commands; use Commands;

package Transactions
  with SPARK_Mode, Always_Terminates
is
   type Clip is record
      B : Text := [others => ' '];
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
       and then D.B (D.N) /= LF);

   function Selected (D : Document) return Wide_Wide_String
   is (D.B (First (D.S) .. Integer'Min (D.N, Last (D.S))))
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
           D.B (R.Indent_From .. R.Indent_From + R.Indent_Count - 1) & LF,
         when Open_Below | New_Line      =>
           LF & D.B (R.Indent_From .. R.Indent_From + R.Indent_Count - 1),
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
                   W.Doc.N = Old.Doc.N - (R.Stop - R.From) + Item'Length
                   and then W.Doc.B (1 .. R.From - 1)
                            = Old.Doc.B (1 .. R.From - 1)
                   and then W.Doc.B (R.From .. R.From + Item'Length - 1) = Item
                   and then W.Doc.B (R.From + Item'Length .. W.Doc.N)
                            = Old.Doc.B (R.Stop .. Old.Doc.N)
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
                               W.Serial = Old.Serial + 1
                               and W.Doc.Id = W.Serial
                               and W.Saved = Old.Saved
                               and W.Pending
                               and W.Future.Size = 0
                               and (if Grouped
                                    then W.Past = Old.Past
                                    else
                                      Pushed
                                        (Old.Past,
                                         W.Past,
                                         (Old.Doc with delta S => Original)))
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
