package body Editor
  with SPARK_Mode
is
   procedure Checkpointed (W : in out Book) is
   begin
      W.Pending := False;
   end Checkpointed;

   procedure Complete
     (W : in out Book; C : in out Controls; Req : Request; Result : IO_Result)
   is
   begin
      C.Info := Completion (Req, Result);
      if Req in Save | Save_Quit and Result in Success | Cleanup_Failed then
         W.Saved := W.Doc.Id;
         W.Pending := Result = Cleanup_Failed;
      elsif Req in Write_Draft | Remove_Draft and Result = Success then
         W.Pending := False;
      elsif Req = Drop_Draft and Result = Success then
         C.Input := (others => <>);
      end if;
   end Complete;

   procedure Accept_Draft
     (W : in out Book; C : in out Controls; Draft : Document) is
   begin
      Restore (W, Draft);
      pragma Assert (Static => Valid (W) and Modified (W));
      C.Input := (others => <>);
      C.Grouped := False;
      C.Goal := W.Doc.S.Head;
      C.Info := Recovered;
   end Accept_Draft;

   procedure Edit_Text
     (W      : in out Book;
      C      : in out Controls;
      Op     : Commands.Action;
      Input  : Wide_Wide_String;
      Result : out Outcome)
   is
      Original : constant Selection := Origin (C, W.Doc);
   begin
      Apply (W, Op, Input, C.Grouped, Original, Result);
      if Result = Rejected then
         C.Info := Full;
         return;
      end if;
      if Entering (Op) then
         C.Original := Original;
         C.Input.Current := Inserting;
      elsif C.Input.Current = Selecting then
         C.Input.Current := Normal;
      end if;
      C.Input.Waiting := None;
      C.Input.Count := 0;
      if Result = Edited then
         C.Grouped := C.Input.Current = Inserting;
      end if;
      C.Goal := W.Doc.S.Head;
   end Edit_Text;

   procedure Recall (W : in out Book; C : in out Controls; Forward : Boolean)
   is
   begin
      if (if Forward then W.Future.Size else W.Past.Size) = 0 then
         C.Info := No_History;
         return;
      end if;
      if Forward then
         Travel (W.Future, W.Past, W.Doc, W.Serial);
      else
         Travel (W.Past, W.Future, W.Doc, W.Serial);
      end if;
      W.Pending := True;
      C.Input := (others => <>);
      C.Grouped := False;
      C.Goal := W.Doc.S.Head;
   end Recall;

   procedure Search
     (D : in out Document; C : in out Controls; Backward : Boolean)
   is
      P : Natural;
   begin
      if C.Pattern.N = 0 then
         return;
      end if;
      P := Commands.Find (D.B, D.N, First (D.S), Value (C.Pattern), Backward);
      if P = 0 then
         C.Info := No_Match;
      else
         D.S := (P, P + C.Pattern.N - 1);
         C.Goal := D.S.Head;
      end if;
   end Search;

   procedure Accumulate (P : in out Paste_State; I : Instruction) is
   begin
      case I.What is
         when Begin_Paste | End_Paste =>
            P.Active := I.What = Begin_Paste;
            P.Overflow := False;
            P.Data.N := 0;

         when Paste_Char              =>
            if P.Data.N = Max then
               P.Overflow := True;
            else
               P.Data.N := P.Data.N + 1;
               P.Data.B (P.Data.N) := I.Glyph;
            end if;

         when others                  =>
            null;
      end case;
   end Accumulate;

   --  The gesture has consumed its key prefix. Only edit instructions
   --  may need a prepared insert group or change the revision.
   procedure Execute
     (W      : in out Book;
      C      : in out Controls;
      Paste  : Paste_State;
      Visual : Layout.Locations;
      State  : Keys;
      I      : Instruction;
      Result : out Outcome)
   with
     Pre  =>
       Valid (W, C)
       and Visual (1) = (1, 0)
       and (if I.What = Edit
              or (I.What = End_Paste
                  and State.Current in Normal | Selecting | Inserting)
            then
              C.Input.Current in Normal | Selecting | Inserting
              and (if I.What = Edit and C.Input.Current = Inserting
                   then not Entering (I.Op))),
     Post =>
       (Runtime => Valid (W, C),
        Static  =>
          Executed (W'Old, W, C'Old, C, Paste, Visual, State, I, Result)
          and (if I.What in Forget | Recover then W = W'Old and C = C'Old))
   is
   begin
      Result := Unchanged;
      case I.What is
         when Keymap.Move                  =>
            if I.How in Up | Down then
               W.Doc.S :=
                 Endpoints
                   (W.Doc.N,
                    W.Doc.S.Anchor,
                    Layout.Vertical
                      (Visual,
                       W.Doc.N,
                       W.Doc.S.Head,
                       C.Goal,
                       I.How,
                       Repeat (State)),
                    I.How,
                    C.Input.Current = Selecting);
            else
               Editing.Move
                 (W.Doc.B,
                  W.Doc.N,
                  W.Doc.S,
                  I.How,
                  C.Input.Current = Selecting,
                  Repeat (State));
               C.Goal := W.Doc.S.Head;
            end if;

         when Collapse                     =>
            W.Doc.S.Anchor := W.Doc.S.Head;
            C.Goal := W.Doc.S.Head;

         when Keymap.Copy                  =>
            Yank (W.Register, W.Doc);

         when Undo | Redo                  =>
            Recall (W, C, I.What = Redo);

         when Submit | Next_Hit | Prev_Hit =>
            if I.What /= Submit or State.Current = Searching then
               Search (W.Doc, C, I.What = Prev_Hit);
            end if;

         when Line_Insert | Line_Append    =>
            C.Original :=
              Line_Selection
                (W.Doc, I.What = Line_Append, State.Current = Selecting);
            W.Doc.S := (others => First (C.Original));
            C.Goal := W.Doc.S.Head;
            C.Input := (Inserting, None, 0);
            C.Grouped := False;

         when Edit | End_Paste             =>
            if I.What = End_Paste
              and (Paste.Overflow
                   or State.Current not in Normal | Selecting | Inserting)
            then
               null;
            elsif W.Serial = Revision_Id'Last then
               C.Info := Exhausted;
            else
               Edit_Text (W, C, Operation (I), Argument (Paste, I), Result);
            end if;

         when others                       =>
            null;
      end case;
   end Execute;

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
   is
      State  : constant Keys := Base (C.Input, E, Paste.Active);
      I      : constant Instruction := Decode (C.Input, E, Paste.Active);
      Shift  : constant Scroll := Page_Shift (State, I, E, Rows);
      Choice : constant Decision :=
        IO_Decision (W, (C with delta Input => State), I);
   begin
      C := Prepared (C, W.Doc.S.Head, Paste, State, I, Choice.Info);
      Req := Choice.IO;
      pragma Assert (Valid (W, C));
      pragma
        Assert
          (if Req = Read_Draft
             then I.What = Recover and W.Serial < Revision_Id'Last);
      pragma
        Assert
          (if Req = Drop_Draft
             then I.What = Forget and C.Input.Current = Recovering);
      Execute (W, C, Paste, Visual, Scaled (State, Shift), I, Result);
      Top :=
        Scrolled
          (Top,
           Visual (W.Doc.S.Head).Line,
           Visual (W.Doc.N + 1).Line,
           Rows,
           Shift,
           State,
           I);
      Accumulate (Paste, I);
   end Handle;
end Editor;
