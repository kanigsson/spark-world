with Editing;      use Editing;
with History;      use History;
with Transactions; use Transactions;
with Commands;
with Layout;
with Keymap;       use Keymap;

package Editor
  with SPARK_Mode, Always_Terminates
is
   use type Commands.Action;
   use type Layout.Point;
   subtype Prompt_Size is Natural range 0 .. 256;
   type Query is record
      B : Wide_Wide_String (1 .. 256) := [others => ' '];
      N : Prompt_Size := 0;
   end record;
   function Value (Q : Query) return Wide_Wide_String
   is (Q.B (1 .. Q.N));
   type Paste_State is record
      Data             : Clip;
      Active, Overflow : Boolean := False;
   end record;
   type Controls is record
      Input           : Keys;
      Prompt, Pattern : Query;
      --  Position establishing the preferred column for vertical motion.
      Goal            : Position := 1;
      Settings        : Layout.Options;
      E_Ink           : Boolean := False;
      Grouped         : Boolean := False;
      Original        : Selection;
      Info            : Notice := Quiet;
   end record;
   function Valid (W : Book; C : Controls) return Boolean
   is (Valid (W)
       and C.Goal <= W.Doc.N + 1
       and (if C.Input.Current = Inserting and not C.Grouped
            then Last (C.Original) <= W.Doc.N + 1)
       and (if C.Grouped then C.Input.Current = Inserting));

   --  State changes following successful or failed file operations. A
   --  failed cleanup after a successful write must leave a retry pending.
   function Initial (Has_Draft : Boolean) return Controls
   is ((Input  =>
          (Current => (if Has_Draft then Recovering else Normal),
           others  => <>),
        others => <>));

   --  An automatic checkpoint preserves the current prompt and message.
   procedure Checkpointed (W : in out Book)
   with Post => (Static => W = (W'Old with delta Pending => False));

   type IO_Result is (Success, Failed, Stale, Cleanup_Failed);
   function Should_Quit (Req : Request; Result : IO_Result) return Boolean
   is (Req = Quit
       or (Result = Success
           and Req in Save_Quit | Write_Draft | Remove_Draft));
   function Completion (Req : Request; Result : IO_Result) return Notice
   is (if Result = Stale
       then Conflict
       elsif Result = Failed and Req in Save | Save_Quit
       then Write_Error
       elsif Result /= Success
       then Draft_Error
       elsif Req in Save | Save_Quit
       then Written
       else Quiet);
   procedure Complete
     (W : in out Book; C : in out Controls; Req : Request; Result : IO_Result)
   with
     Pre  =>
       Valid (W, C)
       and (if Req = Drop_Draft then C.Input.Current = Recovering),
     Post =>
       (Runtime => Valid (W, C),
        Static  =>
          W
          = (W'Old
             with delta
               Saved   =>
                 (if Req in Save | Save_Quit
                    and Result in Success | Cleanup_Failed
                  then W.Doc.Id
                  else W.Saved'Old),
               Pending =>
                 (if Req in Save | Save_Quit and Result = Cleanup_Failed
                  then True
                  elsif Req in Save | Save_Quit | Remove_Draft | Write_Draft
                    and Result = Success
                  then False
                  else W.Pending'Old))
          and C
              = (C'Old
                 with delta
                   Info  => Completion (Req, Result),
                   Input =>
                     (if Req = Drop_Draft and Result = Success
                      then (others => <>)
                      else C.Input'Old)));

   procedure Accept_Draft
     (W : in out Book; C : in out Controls; Draft : Document)
   with
     Pre  => Valid (W, C) and Valid (Draft) and W.Serial < Revision_Id'Last,
     Post =>
       (Runtime => Valid (W, C) and Modified (W),
        Static  =>
          W.Serial = W.Serial'Old + 1
          and W.Doc = (Draft with delta Id => W.Serial)
          and W.Pending
          and W.Saved = W.Saved'Old
          and W.Register = W.Register'Old
          and W.Future.Size = 0
          and Pushed (W.Past'Old, W.Past, W.Doc'Old)
          and C
              = (C'Old
                 with delta
                   Input   => (others => <>),
                   Grouped => False,
                   Goal    => Draft.S.Head,
                   Info    => Recovered));

   function Entering (Op : Commands.Action) return Boolean
   is (Op
       in Commands.Insert
        | Commands.Append
        | Commands.Change
        | Commands.Open_Above
        | Commands.Open_Below);
   function Origin (C : Controls; D : Document) return Selection
   is (if C.Input.Current = Inserting then C.Original else D.S);
   function After_Edit
     (C         : Controls;
      Op        : Commands.Action;
      Before, D : Document;
      Result    : Outcome) return Controls
   is (if Result = Rejected
       then (C with delta Info => Full)
       else
         (C
          with delta
            Input    =>
              (Current =>
                 (if Entering (Op) or C.Input.Current = Inserting
                  then Inserting
                  else Normal),
               others  => <>),
            Original => (if Entering (Op) then Before.S else C.Original),
            Grouped  =>
              (if Result = Edited
               then Entering (Op) or C.Input.Current = Inserting
               else C.Grouped),
            Goal     => D.S.Head));

   function Edit_Step
     (Old, W    : Book;
      Before, C : Controls;
      Op        : Commands.Action;
      Input     : Wide_Wide_String;
      Result    : Outcome) return Boolean
   is (C = After_Edit (Before, Op, Old.Doc, W.Doc, Result)
       and then (declare
                   R : constant Commands.Splice :=
                     Commands.Plan
                       (Old.Doc.B,
                        Old.Doc.N,
                        Old.Doc.S,
                        Op,
                        Linewise (Old.Register));
                 begin
                   Applied
                     (Old,
                      W,
                      Op,
                      R,
                      Payload (Old.Doc, Old.Register, R, Op, Input),
                      Before.Grouped,
                      Origin (Before, Old.Doc),
                      Result)))
   with
     Ghost => Static,
     Pre   =>
       Valid (Old)
       and Old.Serial < Revision_Id'Last
       and Input'Length <= Max
       and (if Op = Commands.Substitute then Input'Length = 1);

   procedure Edit_Text
     (W      : in out Book;
      C      : in out Controls;
      Op     : Commands.Action;
      Input  : Wide_Wide_String;
      Result : out Outcome)
   with
     Pre  =>
       Valid (W, C)
       and W.Serial < Revision_Id'Last
       and Input'Length <= Max
       and (if Op = Commands.Substitute then Input'Length = 1)
       and C.Input.Current in Normal | Selecting | Inserting
       and (if C.Input.Current = Inserting then not Entering (Op)),
     Post =>
       (Runtime => Valid (W, C),
        Static  => Edit_Step (W'Old, W, C'Old, C, Op, Input, Result));

   function Reversed
     (Src, Dst, New_Src, New_Dst : Stack; Before, D : Document) return Boolean
   is (New_Src.Size = Src.Size - 1
       and New_Src.Marks = Src.Marks
       and New_Src.Data = Src.Data
       and Matches (Src, D)
       and Pushed (Dst, New_Dst, Before))
   with Ghost => Static;

   function History_Step
     (Old, W : Book; Before, C : Controls; Forward : Boolean) return Boolean
   is ((if (if Forward then Old.Future.Size else Old.Past.Size) = 0
        then W = Old and C = (Before with delta Info => No_History)
        else
          W.Pending
          and W.Serial = Old.Serial
          and W.Saved = Old.Saved
          and W.Register = Old.Register
          and C
              = (Before
                 with delta
                   Input   => (others => <>),
                   Grouped => False,
                   Goal    => W.Doc.S.Head)
          and (if Forward
               then
                 Reversed
                   (Old.Future, Old.Past, W.Future, W.Past, Old.Doc, W.Doc)
               else
                 Reversed
                   (Old.Past, Old.Future, W.Past, W.Future, Old.Doc, W.Doc))))
   with Ghost => Static;

   procedure Recall (W : in out Book; C : in out Controls; Forward : Boolean)
   with
     Pre  => Valid (W, C),
     Post =>
       (Runtime => Valid (W, C),
        Static  => History_Step (W'Old, W, C'Old, C, Forward));

   function Search_Step
     (Prior, D : Document; Before, C : Controls; Backward : Boolean)
      return Boolean
   is ((declare
          P : constant Natural :=
            (if Before.Pattern.N = 0
             then 0
             else
               Commands.Find
                 (Prior.B,
                  Prior.N,
                  First (Prior.S),
                  Value (Before.Pattern),
                  Backward));
        begin
          (if P = 0
           then
             D = Prior
             and C
                 = (Before
                    with delta
                      Info =>
                        (if Before.Pattern.N = 0
                         then Before.Info
                         else No_Match))
           else
             D = (Prior with delta S => (P, P + Before.Pattern.N - 1))
             and C = (Before with delta Goal => D.S.Head))))
   with Ghost => Static, Pre => Valid (Prior);

   procedure Search
     (D : in out Document; C : in out Controls; Backward : Boolean)
   with
     Pre  => Valid (D) and C.Goal <= D.N + 1,
     Post =>
       (Runtime =>
          Valid (D)
          and then C.Goal <= D.N + 1
          and then D.N = D.N'Old
          and then D.Id = D.Id'Old
          and then C.Input = C.Input'Old
          and then C.Grouped = C.Grouped'Old
          and then C.Original = C.Original'Old,
        Static  => Search_Step (D'Old, D, C'Old, C, Backward));

   function Updated
     (Q : Query; I : Instruction; P : Paste_State; M : Mode) return Query
   is (if I.What in Start_Search | Start_Command
       then (others => <>)
       elsif I.What = Rubout and then Q.N > 0
       then (Q with delta N => Q.N - 1)
       elsif I.What = Add and then Q.N < 256
       then ((Q.B with delta Q.N + 1 => I.Glyph), Q.N + 1)
       elsif I.What = End_Paste
         and then M = Searching
         and then not P.Overflow
         and then P.Data.N <= 256
       then (P.Data.B (1 .. 256), P.Data.N)
       else Q);

   function IO_Decision
     (W : Book; C : Controls; I : Instruction) return Decision
   is (case I.What is
         when Leave   => (Quit, Quiet),
         when Forget  => (Drop_Draft, Quiet),
         when Recover =>
           (if W.Serial = Revision_Id'Last
            then (Stay, Exhausted)
            else (Read_Draft, Quiet)),
         when Submit  =>
           (if C.Input.Current = Command_Line
            then Submit_Command (Value (C.Prompt), Modified (W))
            else (Stay, Quiet)),
         when others  => (Stay, Quiet));

   function Prepared
     (C     : Controls;
      Head  : Position;
      P     : Paste_State;
      State : Keys;
      I     : Instruction;
      Info  : Notice) return Controls
   is (declare
         Next : constant Keys := Keymap.Advance (State, I, C.Prompt.N = 0);
       begin
         (Next,
          Updated (C.Prompt, I, P, State.Current),
          (if I.What = Submit and State.Current = Searching and C.Prompt.N /= 0
           then C.Prompt
           else C.Pattern),
          --  Switching back to file lines establishes a new column.
          (if Info = No_Wrap and C.Settings.Wrap then Head else C.Goal),
          (Wrap    => C.Settings.Wrap and Info /= No_Wrap,
           Numbers => C.Settings.Numbers and Info /= No_Number),
          (if Info = Enable_Eink
           then True
           elsif Info = Disable_Eink
           then False
           else C.E_Ink),
          C.Grouped and Next.Current = Inserting,
          C.Original,
          (if I.What = End_Paste and P.Overflow
           then Too_Long
           elsif I.What = Keymap.Copy
           then Yanked
           else Info)));

   function Accumulated (Old, P : Paste_State; I : Instruction) return Boolean
   is (case I.What is
         when Begin_Paste => P.Active and not P.Overflow and P.Data.N = 0,
         when End_Paste   => not P.Active and not P.Overflow and P.Data.N = 0,
         when Paste_Char  =>
           (if Old.Data.N = Max
            then P = (Old with delta Overflow => True)
            else
              P.Active = Old.Active
              and then P.Overflow = Old.Overflow
              and then P.Data.N = Old.Data.N + 1
              and then P.Data.B (P.Data.N) = I.Glyph
              and then P.Data.B (1 .. Old.Data.N)
                       = Old.Data.B (1 .. Old.Data.N)),
         when others      => Old = P)
   with Ghost => Static;
   procedure Accumulate (P : in out Paste_State; I : Instruction)
   with Post => (Static => Accumulated (P'Old, P, I));

   function Repeat (State : Keys) return Positive
   is (Positive'Max (1, State.Count))
   with Post => Repeat'Result <= Max;
   function Moved
     (Old, W    : Book;
      Before, C : Controls;
      How       : Motion;
      Count     : Positive;
      Visual    : Layout.Locations) return Boolean
   is (declare
         Extend : constant Boolean := Before.Input.Current = Selecting;
         O      : constant Selection :=
           Editing.Origin (Old.Doc.B, Old.Doc.N, Old.Doc.S, How, Extend);
         P      : constant Position :=
           (if How in Up | Down
            then
              Layout.Vertical
                (Visual, Old.Doc.N, O.Head, Before.Goal, How, Count)
            else Walk (Old.Doc.B, Old.Doc.N, O.Head, How, Count, Count));
       begin
         W
         = (Old
            with delta
              Doc =>
                (Old.Doc
                 with delta
                   S => Endpoints (Old.Doc.N, O.Anchor, P, How, Extend)))
         and C
             = (Before
                with delta
                  Goal =>
                    (if How in Up | Down then Before.Goal else W.Doc.S.Head)))
   with
     Ghost => Static,
     Pre   => Valid (Old, Before) and Count <= Max and Visual (1) = (1, 0);

   --  I and A first move to the line boundary, then start an insert.
   --  Undo restores the selection at that boundary.
   function Line_Selection
     (D : Document; At_End : Boolean; Extend : Boolean) return Selection
   is (declare
         P : constant Position :=
           (if At_End
            then Finish (D.B, D.N, D.S.Head)
            else Start (D.B, D.S.Head));
       begin
         ((if Extend then D.S.Anchor else P), P))
   with Pre => Valid (D), Post => Last (Line_Selection'Result) <= D.N + 1;

   function Argument (P : Paste_State; I : Instruction) return Wide_Wide_String
   is (if I.What = End_Paste then P.Data.B (1 .. P.Data.N) else [1 => I.Glyph])
   with
     Post =>
       Argument'Result'Length <= Max
       and (if I.What /= End_Paste then Argument'Result'Length = 1);

   function Operation (I : Instruction) return Commands.Action
   is (if I.What = End_Paste then Commands.Type_Char else I.Op);

   function Executed
     (Old, W    : Book;
      Before, C : Controls;
      P         : Paste_State;
      Visual    : Layout.Locations;
      State     : Keys;
      I         : Instruction;
      Result    : Outcome) return Boolean
   is ((if I.What not in Edit | End_Paste
          or else (I.What = End_Paste
                   and (P.Overflow
                        or State.Current
                           not in Normal | Selecting | Inserting))
          or else Old.Serial = Revision_Id'Last
        then Result = Unchanged)
       and (case I.What is
              when Keymap.Move                  =>
                Moved (Old, W, Before, C, I.How, Repeat (State), Visual),
              when Collapse                     =>
                W
                = (Old
                   with delta
                     Doc =>
                       (Old.Doc with delta S => (others => Old.Doc.S.Head)))
                and C = (Before with delta Goal => Old.Doc.S.Head),
              when Keymap.Copy                  =>
                W = (Old with delta Register => W.Register)
                and W.Register.B (1 .. W.Register.N) = Selected (Old.Doc)
                and C = Before,
              when Undo | Redo                  =>
                History_Step (Old, W, Before, C, I.What = Redo),
              when Submit | Next_Hit | Prev_Hit =>
                (if I.What = Submit and State.Current /= Searching
                 then W = Old and C = Before
                 else
                   W = (Old with delta Doc => W.Doc)
                   and Search_Step
                         (Old.Doc, W.Doc, Before, C, I.What = Prev_Hit)),
              when Line_Insert | Line_Append    =>
                (declare
                   Target : constant Selection :=
                     Line_Selection
                       (Old.Doc,
                        I.What = Line_Append,
                        State.Current = Selecting);
                 begin
                   W
                   = (Old
                      with delta
                        Doc =>
                          (Old.Doc with delta S => (others => First (Target))))
                   and C
                       = (Before
                          with delta
                            Original => Target,
                            Goal     => W.Doc.S.Head,
                            Input    => (Inserting, None, 0),
                            Grouped  => False)),
              when Edit | End_Paste             =>
                (if I.What = End_Paste
                   and (P.Overflow
                        or State.Current not in Normal | Selecting | Inserting)
                 then W = Old and C = Before
                 elsif Old.Serial = Revision_Id'Last
                 then W = Old and C = (Before with delta Info => Exhausted)
                 else
                   Edit_Step
                     (Old,
                      W,
                      Before,
                      C,
                      Operation (I),
                      Argument (P, I),
                      Result)),
              when others                       => W = Old and C = Before))
   with Ghost => Static, Pre => Valid (Old, Before) and Visual (1) = (1, 0);

   --  Translate a page into ordinary vertical steps. Only a decoded
   --  motion can scroll, so prompt and paste input leave the view alone.
   subtype Scroll is Integer range -Max .. Max;
   function Page_Shift
     (State : Keys; I : Instruction; E : K.Key_Event; Rows : Layout.Extent)
      return Scroll
   is (if I.What = Keymap.Move and E.Kind in K.Page_Up | K.Page_Down
       then
         Integer'Min (Max, Repeat (State) * Layout.Page_Height (Rows))
         * (if I.How = Up then -1 else 1)
       else 0);

   function Scaled (State : Keys; Shift : Scroll) return Keys
   is (if Shift = 0 then State else (State with delta Count => abs Shift));

   function Jump (State : Keys; I : Instruction) return Boolean
   is ((I.What = Keymap.Move and I.How in Top | Bottom)
       or I.What in Next_Hit | Prev_Hit
       or (I.What = Submit and State.Current = Searching));

   function Needs_Layout (State : Keys; I : Instruction) return Boolean
   is (I.What = Reframe
       or (I.What = Keymap.Move and I.How in Up | Down)
       or Jump (State, I));

   --  An uncounted z command changes only the viewport. With a count,
   --  the ordinary Top motion has already found the requested file line.
   function Scrolled
     (First, Cursor, Total : Position;
      Rows                 : Layout.Extent;
      Shift                : Scroll;
      State                : Keys;
      I                    : Instruction) return Position
   is (declare
         H : constant Layout.Extent := Layout.Page_Height (Rows);
       begin
       --  Page Down stops at the last full page. It must not scroll
       --  backwards if zt or zz already left space below EOF.
         (if Shift > 0
          then Integer'Max (First, Integer'Min (Total - H + 1, First + Shift))
          elsif Shift < 0
          then Integer'Max (1, First + Shift)
          elsif I.Place = At_Top
          then Cursor
          elsif I.Place = At_Bottom
          then Integer'Max (1, Cursor - H + 1)
          elsif I.Place = Center
            or (Jump (State, I) and Cursor not in First .. First + H - 1)
          then Integer'Max (1, Cursor - H / 2)
          else First));

   --  The event contract links the key grammar, prompt and paste state,
   --  document transition and outgoing I/O request.
   function Transition
     (Old, W       : Book;
      Before, C    : Controls;
      Prev, P      : Paste_State;
      Visual       : Layout.Locations;
      Rows         : Layout.Extent;
      Old_Top, Top : Position;
      E            : K.Key_Event;
      Req          : Request;
      Result       : Outcome) return Boolean
   is (declare
         State         : constant Keys := Base (Before.Input, E, Prev.Active);
         I             : constant Instruction :=
           Decode (Before.Input, E, Prev.Active);
         Shift         : constant Scroll := Page_Shift (State, I, E, Rows);
         Decision_Made : constant Decision :=
           IO_Decision (Old, (Before with delta Input => State), I);
       begin
         Req = Decision_Made.IO
         and Top
             = Scrolled
                 (Old_Top,
                  Visual (W.Doc.S.Head).Line,
                  Visual (W.Doc.N + 1).Line,
                  Rows,
                  Shift,
                  State,
                  I)
         and Accumulated (Prev, P, I)
         and Executed
               (Old,
                W,
                Prepared
                  (Before, Old.Doc.S.Head, Prev, State, I, Decision_Made.Info),
                C,
                Prev,
                Visual,
                Scaled (State, Shift),
                I,
                Result))
   with Ghost => Static, Pre => Valid (Old, Before) and Visual (1) = (1, 0);

   procedure Handle
     (W      : in out Book;
      C      : in out Controls;
      Paste  : in out Paste_State;
      Visual : Layout.Locations;
      Rows   : Layout.Extent;
      Top    : in out Position;
      E      : K.Key_Event;
      Req    : out Request;
      Result : out Outcome)
   with
     Pre  => Valid (W, C) and Visual (1) = (1, 0),
     Post =>
       (Runtime =>
          Valid (W, C)
          and then (if Req = Drop_Draft then C.Input.Current = Recovering)
          and then (if Req = Read_Draft then W.Serial < Revision_Id'Last),
        Static  =>
          Transition
            (W'Old,
             W,
             C'Old,
             C,
             Paste'Old,
             Paste,
             Visual,
             Rows,
             Top'Old,
             Top,
             E,
             Req,
             Result));
end Editor;
