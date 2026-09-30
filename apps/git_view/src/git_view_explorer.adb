with Tui.Pager.Engine;
with Tui.App_Kit.Search_Input;
with Tui.Text;
with Tui.Panes;
with Tui.Panes.Clip;
with Tui.Panes.Gesture;
with Tui.Panes.Highlight;
with Tui.Panes.Layout;
with Tui.Panes.List;
with Tui.Panes.Selection;
with Tui.Term.Clipboard;
with Ore.Images;
with Git_View_Highlight;
with Git_View_Syntax;
with Git_View_Theme;

package body Git_View_Explorer
  with
    SPARK_Mode    => On,
    Refined_State =>
      (State =>
         (V,
          Stack,
          Data,
          Loading,
          Input_Mode,
          Editor,
          Places,
          Weights,
          Rows,
          Screen_Width,
          Mouse,
          Message,
          Browsing))
is
   package M renames Git_View_Model;
   package R renames Git_View_Repository;
   package E renames Tui.Pager.Engine;
   package Edit renames Tui.App_Kit.Search_Input;
   package Pan renames Tui.Panes;
   package Lay renames Tui.Panes.Layout;
   package Gest renames Tui.Panes.Gesture;
   package Mark renames Tui.Panes.Highlight;
   package Clip renames Tui.Panes.Clip;
   package List renames Tui.Panes.List;
   use type Gest.Gesture_Kind;
   use type M.Pane;
   use type M.Source_Side;
   use type M.Base_Mode;
   use type M.Snapshot_Kind;
   use type M.Text;
   use type Tui.Text.Doc_Ref;
   use type R.Target_Ref;
   use type R.Mark_Ref;
   use type R.Landmark_Ref;
   use type R.Mark;
   use type R.Row_Kind;
   use type E.Effect;
   use Tui.Surface;
   use Tui.Input;
   V          : M.View_State;
   Stack      : M.Navigation;
   Data       : R.Frame;
   Loading    : Boolean := False;
   --  True while the reader is moving over rows rather than opening them:
   --  the place browsing started from is already on the stack, so the moves
   --  that follow do not each record one of their own.
   Browsing   : Boolean := False;
   type Prompt is
     (No_Prompt, File_Search, Repository_Search, Snapshot_Prompt, Base_Prompt);
   Input_Mode : Prompt := No_Prompt;
   Editor     : Edit.Editor;
   Rows       : Row_Count := 0;
   Message    : M.Text;

   ---------------------------------------------------------------------------
   --  The pane row
   --
   --  Three panes side by side with a separator between each pair. The
   --  source pane gives up its place last, because it is what the explorer
   --  is built around; the tree gives up first, since a scope can be
   --  reached by search instead. Below three panes' worth of minimum width
   --  the row narrows a pane at a time, and the focused pane always
   --  survives, so narrowing the terminal keeps showing what you were
   --  looking at.
   ---------------------------------------------------------------------------

   Min_Pane_Width : constant := 28;

   function Index_Of (P : M.Pane) return Pan.Pane_Index
   is (M.Pane'Pos (P) + 1);

   --  Total, so that a pane index taken from the pane layer needs no bounds
   --  reasoning at every use.
   function Named (I : Pan.Pane_Index) return M.Pane
   is (if I = 1
       then M.History_Pane
       elsif I = 2
       then M.Tree_Pane
       else M.Source_Pane);

   subtype Places_Array is Lay.Placement_Array (1 .. 3);
   type Weight_Array is array (M.Pane) of Pan.Weight_Percent;

   --  History lines carry the longest text of the three panes while the
   --  source pane needs no more than ordinary code width, so the left
   --  column takes the larger share of a wide terminal. A separator drag
   --  moves these.
   Weights : Weight_Array :=
     (M.History_Pane => 30, M.Tree_Pane => 25, M.Source_Pane => 45);

   Places       : Places_Array := (others => (Start_Col => 0, Cols => 0));
   Screen_Width : Col_Count := 0;

   function Specs return Lay.Specs_Array
   is (1 =>
         (Weight   => Weights (M.History_Pane),
          Min_Cols => Min_Pane_Width,
          Priority => 1),
       2 =>
         (Weight   => Weights (M.Tree_Pane),
          Min_Cols => Min_Pane_Width,
          Priority => 2),
       3 =>
         (Weight   => Weights (M.Source_Pane),
          Min_Cols => Min_Pane_Width,
          Priority => 0));

   --  Scrolling a pane here also gives it the keyboard, unlike the legacy
   --  viewer: the explorer's panes are a chain you follow with the pointer,
   --  so the pane you just scrolled is the one you mean to act on next.
   Mouse       : Gest.Recognizer;
   Mouse_Rules : constant Gest.Policy :=
     (Wheel => Gest.Under_Cursor_And_Focus, others => <>);

   procedure Reload
   with Global => (Input => V, Output => (Loading, Message), In_Out => R.State)
   is
   begin
      R.Request (V);
      Loading := True;
      Message := M.To_Text ("");
   end Reload;

   --  Where back returns to. An explicit jump records the location it
   --  starts from; browsing records only the location it started from,
   --  however many rows it then moves over.
   procedure Record_Location (Browse : Boolean := False)
   with Global => (Input => V, In_Out => (Stack, Browsing))
   is
   begin
      if not Browsing then
         M.Push (Stack, V);
      end if;
      Browsing := Browse;
   end Record_Location;

   procedure Init
     (From   : Git_View_Source.Revision;
      Filter : Git_View_Source.Filters;
      Kind   : M.Snapshot_Kind;
      Base   : Git_View_Source.Revision;
      Path   : String) is
   begin
      V.History_Root := From;
      V.History_Filter := Filter;
      V.Snapshot := M.To_Text (Git_View_Source.Image (From));
      V.Kind := Kind;
      if Base.Len > 0 then
         M.Mark_Base (V, M.To_Text (Git_View_Source.Image (Base)));
      end if;
      --  A file named at startup is what the reader came to look at: it is
      --  open, and the history is its history.
      if Path'Length > 0 then
         M.Select_Scope (V, M.To_Text (Path));
         M.Set_Focus (V, M.Source_Pane);
      end if;
      Reload;
   end Init;

   --  A pane's selection is what its right-hand neighbour follows, so it
   --  follows in turn whatever was chosen elsewhere: a snapshot picked at
   --  startup, from the revision prompt or with the worktree and index
   --  keys, and a scope reached by back and forward, by a trace or by the
   --  file jumps. A row that already names it is left alone, and a value no
   --  row names -- a commit outside a filtered history, a file absent from
   --  the snapshot -- leaves the selection where it is.
   procedure Align_Selection (P : M.Pane; Wanted : String)
   with Global => (Input => Data, In_Out => V), Pre => P /= M.Source_Pane
   is
      Row   : Tui.Text.Line_Number := 1;
      Total : Tui.Text.Line_Total := 0;
      Found : Boolean := False;
   begin
      if Wanted'Length = 0 then
         return;
      end if;
      --  Each pane reaches its rows through its own branch: an access value
      --  read out of the frame would be a move, and the frame keeps
      --  ownership of what it carries.
      case P is
         when M.History_Pane =>
            if Data.Commits = null
              or else (V.Selected (P) in Data.Commits'Range
                       and then R.Commit_Id (Data, V.Selected (P)) = Wanted)
            then
               return;
            end if;
            for I in Data.Commits'Range loop
               if R.Commit_Id (Data, I) = Wanted then
                  Row := I;
                  Found := True;
                  exit;
               end if;
            end loop;
            if Data.History /= null then
               Total := Tui.Text.Line_Count (Data.History.Idx);
            end if;

         when M.Tree_Pane    =>
            if Data.Paths = null
              or else (V.Selected (P) in Data.Paths'Range
                       and then R.Path (Data, V.Selected (P)) = Wanted)
            then
               return;
            end if;
            for I in Data.Paths'Range loop
               if R.Path (Data, I) = Wanted then
                  Row := I;
                  Found := True;
                  exit;
               end if;
            end loop;
            if Data.Tree /= null then
               Total := Tui.Text.Line_Count (Data.Tree.Idx);
            end if;

         when M.Source_Pane  =>
            return;
      end case;
      if Found then
         V.Selected (P) := Row;
         --  Reveal, not a viewport jump: the rows above the one being
         --  selected stay where they are, so the worktree and index rows
         --  remain at the head of the history while one of them is current.
         if Row <= Total then
            List.Reveal (V.Views (P), Row, Total);
         end if;
      end if;
   end Align_Selection;

   --  The position is kept as a line of the file rather than as a row of
   --  the pane, so it can be looked for again after a change of side, of
   --  folding or of revision. The row under the cursor says which line
   --  that is, and in which side's numbering.
   procedure Sync_Cursor with Global => (Input => Data, In_Out => V) is
      Info    : constant R.Row_Info :=
        R.Line_Of (Data, V.Selected (M.Source_Pane));
      On_Base : constant Boolean :=
        Info.Kind = R.Base_Row
        or else (Info.Kind = R.Fold_Row and then V.Side = M.Base);
   begin
      if Info.Kind /= R.Plain_Row and then Info.Line > 0 then
         V.Cursor_Line := Info.Line;
         V.Cursor_Origin :=
           (if On_Base then Data.Resolved_Base else Data.Resolved_Snapshot);
      end if;
   end Sync_Cursor;

   --  Put the cursor on Row, which becomes the Offset-th row of the pane
   --  where the document allows: a position carried from elsewhere keeps
   --  its place on screen, so stepping through revisions reads as the code
   --  changing under a still cursor.
   procedure Place_Cursor (Row : Tui.Text.Line_Number; Offset : Natural)
   with Global => (Input => Data, In_Out => V)
   is
   begin
      if Data.Source = null then
         return;
      end if;
      declare
         Total : constant Tui.Text.Line_Total :=
           Tui.Text.Line_Count (Data.Source.Idx);
      begin
         if Total = 0 then
            return;
         end if;
         V.Selected (M.Source_Pane) := Tui.Text.Line_Number'Min (Row, Total);
         E.Go_To_Line
           (V.Views (M.Source_Pane),
            (if V.Selected (M.Source_Pane) > Offset
             then V.Selected (M.Source_Pane) - Offset
             else 1),
            Total);
      end;
      Sync_Cursor;
   end Place_Cursor;

   procedure Tick (Dirty : out Boolean) is
      Ready  : Boolean;
      --  Where the cursor sat on screen before the frame arrived.
      Offset : Natural := Natural (Rows) / 3;
      Fresh  : Boolean;
   begin
      R.Poll (Data, Ready);
      Dirty := Ready;
      if Ready then
         Loading := False;
         Fresh := V.Cursor_Line = 0;
         if Data.Traced then
            --  A trace moved the frame to where the line came from; the
            --  navigation state follows it there.
            M.Select_Snapshot (V, Data.Traced_Snapshot);
            V.Base_Choice := M.Parent_Base;
            V.Base := M.To_Text ("");
            if Data.Traced_Scope /= V.Scope then
               M.Select_Scope (V, Data.Traced_Scope);
            end if;
            V.Reseed := False;
            V.Side := M.Both;
            V.Cursor_Origin := Data.Traced_Snapshot;
            V.Cursor_Line := Data.Traced_Line;
            Fresh := True;
         end if;
         if V.Kind = M.Commit and then Data.Resolved_Snapshot.Last > 0 then
            V.Snapshot := Data.Resolved_Snapshot;
         end if;
         if V.Base_Choice = M.Explicit_Base
           and then Data.Resolved_Base.Last > 0
         then
            V.Base := Data.Resolved_Base;
         end if;
         if Data.Scope /= V.Scope then
            --  The comparison chose the path: no position came with it.
            V.Scope := Data.Scope;
            Fresh := True;
         end if;
         V.Reseed := False;
         Align_Selection (M.History_Pane, M.Image (Data.Timeline_Row));
         Align_Selection (M.Tree_Pane, M.Image (V.Scope));
         if not Fresh
           and then V.Selected (M.Source_Pane)
                    >= E.Top_Line (V.Views (M.Source_Pane))
         then
            Offset :=
              V.Selected (M.Source_Pane)
              - E.Top_Line (V.Views (M.Source_Pane));
         end if;
         if Data.Cursor_Row > 0 then
            Place_Cursor (Data.Cursor_Row, Offset);
         end if;
         if Data.Opened_Fold > 0 then
            M.Expand (V, Data.Opened_Fold);
         end if;
         Message := Data.Notice;
      end if;
   end Tick;

   procedure Stop is
   begin
      R.Stop;
      R.Free (Data);
   end Stop;

   procedure Put
     (S       : in out Surface;
      Row     : Row_Index;
      Text    : String;
      Inverse : Boolean := False)
   with Pre => Row <= S.Rows
   is
      C : Col_Count := 0;
   begin
      for Ch of Text loop
         exit when C >= S.Cols;
         C := C + 1;
         Set
           (S,
            Row,
            C,
            (Glyph      =>
               (if Character'Pos (Ch) < 32 or else Ch = ASCII.DEL
                then '?'
                else Wide_Wide_Character'Val (Character'Pos (Ch))),
             Attributes => (Inverse => Inverse, others => False),
             others     => <>));
      end loop;
   end Put;

   function Input_Text return M.Text is
      B : constant Tui.Text.Buffer := Edit.Bytes (Editor);
      T : M.Text;
   begin
      for I in B'Range loop
         T.Data (I) := Character'Val (B (I));
      end loop;
      T.Last := B'Length;
      return T;
   end Input_Text;

   --  A line range being drawn or already followed, as the rows of the
   --  frame on screen name it: only in the version it was drawn in.
   function In_Range_Shown (Info : R.Row_Info) return Boolean
   is (Info.Kind = R.Target_Row
       and then ((V.Anchor_Line > 0
                  and then V.Cursor_Origin = Data.Resolved_Snapshot
                  and then Info.Line
                           >= Natural'Min (V.Anchor_Line, V.Cursor_Line)
                  and then Info.Line
                           <= Natural'Max (V.Anchor_Line, V.Cursor_Line))
                 or else (M.Has_Range (V)
                          and then V.Range_Origin = Data.Resolved_Snapshot
                          and then Info.Line >= V.Range_First
                          and then Info.Line <= V.Range_Last)))
   with Global => (Input => (V, Data));

   function Side_Label return String
   is (case V.Side is
         when M.Both   => "UNIFIED",
         when M.Target => "TARGET",
         when M.Base   => "BASE")
   with Global => (Input => V);

   function History_Label return String
   is (if M.Has_Range (V)
       then
         M.Timeline (V)
         & ":"
         & Ore.Images.Decimal (V.Range_First)
         & "-"
         & Ore.Images.Decimal (V.Range_Last)
       elsif M.Timeline (V)'Length > 0
       then M.Timeline (V)
       else "all")
   with
     Global => (Input => V),
     Post   => History_Label'Result'Length <= M.Max_Text + 64;

   procedure Paint_Pane
     (S       : in out Surface;
      P       : M.Pane;
      Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index)
   with
     Pre =>
       Rows + 3 <= S.Rows
       and then Lay.Shown (Places (Index_Of (P)))
       and then Places (Index_Of (P)).Start_Col >= 1
       and then Places (Index_Of (P)).Start_Col
                - 1
                + Places (Index_Of (P)).Cols
                <= Natural (S.Cols)
       and then Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Index)
   is
      Place        : constant Lay.Placement := Places (Index_Of (P));
      Width        : constant Col_Count := Col_Count (Place.Cols);
      At_Col       : constant Col_Index := Col_Index (Place.Start_Col);
      Total        : constant Tui.Text.Line_Total :=
        Tui.Text.Line_Count (Index);
      Part         : Surface := Blank (Rows, Width);
      Title        : Surface := Blank (1, Width);
      --  Sizing a viewport clamps its offset to the document it is given,
      --  and selecting a row clamps it to the document's length. While a
      --  load is in flight the document on screen is the previous one but
      --  the view state already describes the one being fetched, so doing
      --  either against the held frame would clamp an offset or a row that
      --  is perfectly valid in the frame about to arrive. Render the held
      --  frame through copies and leave the view state alone; the paint
      --  that follows the frame does the real sizing.
      Stale        : constant Boolean := Loading;
      View         : E.Instance := V.Views (P);
      Row_Selected : Tui.Text.Line_Number := V.Selected (P);
      Lang         : constant Git_View_Syntax.Language :=
        (if P = M.Source_Pane
         then Git_View_Syntax.Path_Language (M.Image (Data.Scope))
         else Git_View_Syntax.Plain);
   begin
      E.Resize (View, Natural (Rows), Natural (Width), Total);
      if Total > 0 then
         List.Clamp (View, Total, Row_Selected);
      end if;
      if not Stale then
         V.Views (P) := View;
         V.Selected (P) := Row_Selected;
      end if;
      E.Render (View, Part, Content, Index);

      if P = M.Source_Pane then
         for Row in Row_Index range 1 .. Rows loop
            declare
               Line : constant Natural :=
                 E.Top_Line (View) + Natural (Row) - 1;
               Kind : R.Mark := R.Normal;
               Info : constant R.Row_Info :=
                 (if Line in Tui.Text.Line_Number
                  then R.Line_Of (Data, Line)
                  else (Kind => R.Plain_Row, Line => 0));
               Span : constant Boolean := In_Range_Shown (Info);
            begin
               if Data.Marks /= null and then Line in Data.Marks'Range then
                  Kind := Data.Marks (Line);
               end if;
               for C in Col_Index range 1 .. Part.Cols loop
                  declare
                     Cell_Value : Cell := Get (Part, Row, C);
                  begin
                     case Kind is
                        when R.Ghost                =>
                           Cell_Value.Background :=
                             Git_View_Theme.Removed_Background;
                           Cell_Value.Attributes.Italic := True;

                        when R.Addition             =>
                           Cell_Value.Background :=
                             Git_View_Theme.Added_Background;

                        when R.Removal              =>
                           Cell_Value.Background :=
                             Git_View_Theme.Removed_Background;

                        when R.Hunk_Header | R.Fold =>
                           Cell_Value.Foreground := Git_View_Theme.Hunk_Color;

                        when R.Normal               =>
                           null;
                     end case;
                     Cell_Value.Attributes.Underline := Span;
                     Set (Part, Row, C, Cell_Value);
                  end;
               end loop;
               if Line <= Total
                 and then Kind /= R.Hunk_Header
                 and then Kind /= R.Fold
               then
                  declare
                     Text_Line : constant Tui.Text.Buffer :=
                       Tui.Text.Line (Index, Content, Line);
                     Offset    : constant Tui.Text.Byte_Count :=
                       Git_View_Syntax.Content_Offset
                         (Text_Line, Info.Kind /= R.Plain_Row);
                  begin
                     Git_View_Highlight.Source_Line
                       (Part, Row, Text_Line, Lang, Offset, E.Left_Col (View));
                  end;
               end if;
            end;
         end loop;
      end if;

      --  The current row of a pane, which is one row and no more. In the
      --  source it is the cursor, the position the other panes are asked
      --  about.
      --
      --  The row is computed from the selection rather than looked for while
      --  walking the pane: a screen row and a document line determine each
      --  other, so a search over the rows can only ever find the one this
      --  arithmetic names, and the single call is what makes "exactly one row
      --  is marked" a property of this code rather than of a loop's shape.
      --  A selection outside the visible slice -- the pane has no document
      --  yet, so nothing clamped it -- marks nothing.
      if Row_Selected >= E.Top_Line (View)
        and then Row_Selected - E.Top_Line (View) < Natural (Rows)
      then
         if P /= M.Source_Pane then
            pragma Assert (No_Inverse (Part));
         end if;
         Mark.Row (Part, Row_Index (Row_Selected - E.Top_Line (View) + 1));
      end if;

      --  A retained mouse selection sits on top of the pane's own colours,
      --  toggling inverse video so it stays legible over a selected row.
      if Gest.Has_Selection (Mouse)
        and then Named (Gest.Selected_Pane (Mouse)) = P
      then
         declare
            First, Last : Tui.Panes.Selection.Position;
         begin
            Gest.Selected_Range (Mouse, First, Last);
            Mark.Overlay
              (Part, E.Top_Line (View), E.Left_Col (View), First, Last);
         end;
      end if;

      Put
        (Title,
         1,
         (case P is
            when M.History_Pane => "HISTORY / " & History_Label,
            when M.Tree_Pane    =>
              "TREE / "
              & (if V.Base_Choice = M.No_Base
                 then "ALL_FILES"
                 else M.Tree_Visibility'Image (V.Visibility))
              & (if V.Directory.Last > 0
                 then " / " & M.Image (V.Directory)
                 else ""),
            when M.Source_Pane  =>
              "SOURCE / "
              & Side_Label
              & (if V.Base_Choice = M.No_Base then " / NO BASE" else "")
              & (if V.Unfolded then " / UNFOLDED" else "")
              & (if V.Blame then " / BLAME" else "")),
         V.Focus = P);
      Copy (Title, S, 1, At_Col);
      Copy (Part, S, 2, At_Col);
   end Paint_Pane;

   procedure Paint (S : in out Surface) is
   begin
      Places := (others => (Start_Col => 0, Cols => 0));
      Rows := 0;
      Screen_Width := S.Cols;
      if S.Rows < 5 or else S.Cols < 1 then
         return;
      end if;
      Rows := S.Rows - 4;

      Lay.Compute
        (Specs      => Specs,
         Total_Cols => S.Cols,
         Focused    => Index_Of (V.Focus),
         Maximized  => V.Maximized,
         Separators => True,
         Rule       => Lay.Keep_Focused,
         Result     => Places);

      --  A frame already loaded stays on screen while the next one is
      --  fetched. The alternative -- blanking the panes down to a banner --
      --  makes every keystroke two full-screen repaints a few tens of
      --  milliseconds apart, which is seen as a flash rather than as
      --  progress. Holding the last frame means a keystroke costs only the
      --  cells it actually changes: the selected row moves at once, and the
      --  panes that follow it catch up when the worker answers. Only the
      --  first load, with nothing to hold, shows the banner.
      if not R.Loaded (Data) then
         if Loading then
            Put
              (S,
               1,
               "Loading repository... (navigation and q remain available)");
         end if;
      else
         if Lay.Shown (Places (Index_Of (M.History_Pane))) then
            Paint_Pane
              (S, M.History_Pane, Data.History.Bytes, Data.History.Idx);
         end if;
         if Lay.Shown (Places (Index_Of (M.Tree_Pane))) then
            Paint_Pane (S, M.Tree_Pane, Data.Tree.Bytes, Data.Tree.Idx);
         end if;
         if Lay.Shown (Places (Index_Of (M.Source_Pane))) then
            Paint_Pane (S, M.Source_Pane, Data.Source.Bytes, Data.Source.Idx);
         end if;

         --  A separator column between each adjacent pair, leaning towards
         --  the pane that has the keyboard.
         for P in M.Pane loop
            declare
               Place : constant Lay.Placement := Places (Index_Of (P));
            begin
               if Lay.Shown (Place)
                 and then P /= M.Source_Pane
                 and then Lay.Shown (Places (Index_Of (M.Pane'Succ (P))))
               then
                  Mark.Separator
                    (S,
                     At_Col      => Col_Index (Place.Start_Col + Place.Cols),
                     Rows        => Rows + 1,
                     Points_Left => V.Focus = P,
                     Foreground  => (Palette, 4));
               end if;
            end;
         end loop;
      end if;
      declare
         Snapshot : constant M.Text :=
           (if Loading then V.Snapshot else Data.Resolved_Snapshot);
         Base     : constant M.Text :=
           (if Loading then V.Base else Data.Resolved_Base);
      begin
         --  The panes still show the previous frame while one is in flight,
         --  so the status line is where that is said: one word, in the place
         --  the reader already looks for what is on screen.
         Put
           (S,
            S.Rows - 1,
            "snapshot: "
            & Snapshot.Data (1 .. Natural'Min (12, Snapshot.Last))
            & "  base: "
            & (case V.Base_Choice is
                 when M.No_Base       => "none",
                 when M.Explicit_Base =>
                   Base.Data (1 .. Natural'Min (12, Base.Last)) & " (marked)",
                 when M.Parent_Base   =>
                   Base.Data (1 .. Natural'Min (12, Base.Last)))
            & "  scope: "
            & M.Scope_Label (M.Image (V.Scope))
            & (if V.Cursor_Line > 0 and then M.Is_File (M.Image (V.Scope))
               then "  line: " & Ore.Images.Decimal (V.Cursor_Line)
               else "")
            & "  source: "
            & Side_Label
            & (if Loading and then R.Loaded (Data) then "  [loading]" else ""),
            True);
      end;
      if Input_Mode /= No_Prompt then
         Put
           (S,
            S.Rows,
            Prompt'Image (Input_Mode) & ": " & M.Image (Input_Text),
            True);
      elsif Message.Last > 0 then
         Put (S, S.Rows, M.Image (Message));
      else
         Put
           (S,
            S.Rows,
            "Tab panes  [/] older/newer  (/) hunks  {/} files  v blink  u unified  e/E folds  B blame  t/T trace  V range  m mark base  x no base  a tree  / search  S repo-search  c snapshot  b base  w/i worktree/index  BS back  Alt-Right forward");
      end if;
      if V.Anchor_Line > 0 then
         Put
           (S,
            S.Rows - 2,
            "selecting lines from "
            & Ore.Images.Decimal (V.Anchor_Line)
            & ": move, then V to follow their history, Esc to cancel");
      elsif V.Directory.Last > 0 or else V.Repository_Search.Last > 0 then
         Put
           (S,
            S.Rows - 2,
            "history of: "
            & History_Label
            & "  search: "
            & M.Image (V.Repository_Search));
      elsif V.History_Filter.Path.Len > 0 then
         Put
           (S,
            S.Rows - 2,
            "history filter: "
            & Git_View_Source.Image (V.History_Filter.Path));
      end if;
   end Paint;

   procedure Drive (Cmd : E.Command)
   with Global => (Input => Data, In_Out => V)
   is
      Result : E.Effect;
   begin
      case V.Focus is
         when M.History_Pane =>
            if Data.History /= null then
               E.Handle
                 (V.Views (V.Focus),
                  Cmd,
                  Data.History.Bytes,
                  Data.History.Idx,
                  Result);
            end if;

         when M.Tree_Pane    =>
            if Data.Tree /= null then
               E.Handle
                 (V.Views (V.Focus),
                  Cmd,
                  Data.Tree.Bytes,
                  Data.Tree.Idx,
                  Result);
            end if;

         when M.Source_Pane  =>
            if Data.Source /= null then
               E.Handle
                 (V.Views (V.Focus),
                  Cmd,
                  Data.Source.Bytes,
                  Data.Source.Idx,
                  Result);
               --  A search hit is where the reader asked to go: the cursor
               --  goes with it, to the matching line, which the last page
               --  of a file does not scroll to the top.
               if Result = E.Search_Hit
                 and then E.Last_Hit (V.Views (M.Source_Pane)) >= 1
               then
                  V.Selected (M.Source_Pane) :=
                    E.Last_Hit (V.Views (M.Source_Pane));
               elsif Tui.Text.Line_Count (Data.Source.Idx) > 0 then
                  List.Clamp
                    (V.Views (M.Source_Pane),
                     Tui.Text.Line_Count (Data.Source.Idx),
                     V.Selected (M.Source_Pane));
               end if;
               Sync_Cursor;
            end if;
      end case;
   end Drive;

   --  Move the cursor of the source pane, as a list pane moves its
   --  selection: the viewport follows only when the cursor would leave it.
   procedure Move_Cursor (How : List.Sel_Move)
   with Global => (Input => Data, In_Out => V)
   is
      Changed : Boolean;
   begin
      if Data.Source = null or else Tui.Text.Line_Count (Data.Source.Idx) = 0
      then
         return;
      end if;
      if V.Selected (M.Source_Pane) > Tui.Text.Line_Count (Data.Source.Idx)
      then
         V.Selected (M.Source_Pane) := Tui.Text.Line_Count (Data.Source.Idx);
      end if;
      List.Move
        (V.Views (M.Source_Pane),
         How,
         Data.Source.Bytes,
         Data.Source.Idx,
         V.Selected (M.Source_Pane),
         Changed);
      Sync_Cursor;
   end Move_Cursor;

   --  The panes to the right of the one being moved through follow the row
   --  under the selection: a commit or a file is seen by arriving on it,
   --  and opening it with Enter is what keeps it.
   procedure Preview (P : M.Pane)
   with
     Global =>
       (Input  => Data,
        In_Out => (V, Stack, Loading, Message, Browsing, R.State))
   is
      Row : constant Tui.Text.Line_Number := V.Selected (P);
   begin
      if P = M.History_Pane
        and then Data.Commits /= null
        and then Row in Data.Commits'Range
      then
         declare
            Id   : constant String := R.Commit_Id (Data, Row);
            Kind : constant M.Snapshot_Kind := M.Row_Kind (Id);
            Name : constant String := M.Row_Snapshot (Id);
         begin
            if Id'Length in 1 .. M.Max_Text
              and then (Kind /= V.Kind or else Name /= M.Image (V.Snapshot))
            then
               Record_Location (Browse => True);
               M.Select_Snapshot (V, M.To_Text (Name), Kind);
               Reload;
            end if;
         end;
      elsif P = M.Tree_Pane
        and then Data.Paths /= null
        and then Row in Data.Paths'Range
      then
         declare
            Target : constant String := R.Path (Data, Row);
         begin
            --  A directory names a history scope rather than a file: it is
            --  opened deliberately, not by being passed over.
            if Target'Length in 1 .. M.Max_Text
              and then Target (Target'Last) /= '/'
              and then Target /= M.Image (V.Scope)
            then
               Record_Location (Browse => True);
               M.Select_Scope (V, M.To_Text (Target));
               Reload;
            end if;
         end;
      end if;
   end Preview;

   procedure Move_Selection (Down : Boolean)
   with
     Global =>
       (Input  => (Data, Rows),
        In_Out => (V, Stack, Loading, Message, Browsing, R.State))
   is
      Total : Natural := 0;
   begin
      case V.Focus is
         when M.History_Pane =>
            if Data.History /= null then
               Total := Tui.Text.Line_Count (Data.History.Idx);
            end if;

         when M.Tree_Pane    =>
            if Data.Tree /= null then
               Total := Tui.Text.Line_Count (Data.Tree.Idx);
            end if;

         when M.Source_Pane  =>
            Move_Cursor ((if Down then List.Sel_Down else List.Sel_Up));
            return;
      end case;
      if Down then
         if V.Selected (V.Focus) < Total
           and then V.Selected (V.Focus) < Tui.Text.Line_Number'Last
         then
            V.Selected (V.Focus) := V.Selected (V.Focus) + 1;
         end if;
      elsif V.Selected (V.Focus) > 1 then
         V.Selected (V.Focus) := V.Selected (V.Focus) - 1;
      end if;
      if V.Selected (V.Focus) < E.Top_Line (V.Views (V.Focus)) then
         Drive (E.Line_Up);
      elsif V.Selected (V.Focus)
        >= E.Top_Line (V.Views (V.Focus)) + Natural (Rows)
      then
         Drive (E.Line_Down);
      end if;
      Preview (V.Focus);
   end Move_Selection;

   --  One step along the history, older or newer, from whichever pane has
   --  the keyboard. The path and the position stay: when the history is
   --  that of the open file, this is walking the file through time with
   --  the cursor on the same line of code.
   procedure Step (Older : Boolean)
   with
     Global =>
       (Input  => Data,
        In_Out => (V, Stack, Loading, Message, Browsing, R.State))
   is
      Total : Tui.Text.Line_Total := 0;
      Row   : Tui.Text.Line_Number := V.Selected (M.History_Pane);
   begin
      if Data.History = null then
         return;
      end if;
      Total := Tui.Text.Line_Count (Data.History.Idx);
      if Older and then Row < Total then
         Row := Row + 1;
      elsif not Older and then Row > 1 then
         Row := Row - 1;
      else
         Message :=
           M.To_Text
             ((if Older then "no older revision" else "no newer revision"));
         return;
      end if;
      V.Selected (M.History_Pane) := Row;
      if Row <= Total then
         List.Reveal (V.Views (M.History_Pane), Row, Total);
      end if;
      Sync_Cursor;
      Preview (M.History_Pane);
   end Step;

   --  Give a pane the keyboard; when that changes what the history
   --  follows, the history is walked again.
   procedure Enter_Pane (P : M.Pane)
   with Global => (Input => Data, In_Out => (V, Loading, Message, R.State))
   is
      Had_Range : constant Boolean := M.Has_Range (V);
      Before    : constant M.Text := M.To_Text (M.Timeline (V));
   begin
      if P = M.Source_Pane then
         Sync_Cursor;
      end if;
      M.Set_Focus (V, P);
      if M.Has_Range (V) /= Had_Range
        or else M.To_Text (M.Timeline (V)) /= Before
      then
         Reload;
      end if;
   end Enter_Pane;

   procedure Follow
   with
     Global =>
       (Input  => Data,
        In_Out => (V, Stack, Loading, Message, Browsing, R.State))
   is
      Row : constant Tui.Text.Line_Number := V.Selected (V.Focus);
   begin
      if V.Focus = M.History_Pane
        and then Data.Commits /= null
        and then Row in Data.Commits'Range
      then
         declare
            Id : constant String := R.Commit_Id (Data, Row);
         begin
            if Id'Length <= M.Max_Text then
               Record_Location;
               if M.Row_Kind (Id) /= V.Kind
                 or else M.Row_Snapshot (Id) /= M.Image (V.Snapshot)
               then
                  M.Select_Snapshot
                    (V, M.To_Text (M.Row_Snapshot (Id)), M.Row_Kind (Id));
               end if;
               M.Set_Focus (V, M.Tree_Pane);
               Reload;
            end if;
         end;
      elsif V.Focus = M.Tree_Pane
        and then Data.Paths /= null
        and then Row in Data.Paths'Range
        and then R.Path (Data, Row)'Length in 1 .. M.Max_Text
      then
         declare
            Name   : constant String := R.Path (Data, Row);
            Target : constant M.Text := M.To_Text (Name);
         begin
            Record_Location;
            if Name (Name'Last) = '/' then
               --  A directory scopes the history to itself; opening it
               --  again widens the history back to everything.
               V.Directory :=
                 (if V.Directory = Target then M.To_Text ("") else Target);
               Reload;
            else
               if Target /= V.Scope then
                  M.Select_Scope (V, Target);
               end if;
               if V.Repository_Search.Last > 0 then
                  --  A search result names a line: arrive on it.
                  V.Cursor_Origin := Data.Resolved_Snapshot;
                  V.Cursor_Line := Data.Paths (Row).Line;
               end if;
               M.Set_Focus (V, M.Source_Pane);
               Reload;
            end if;
         end;
      elsif V.Focus = M.Source_Pane
        and then R.Line_Of (Data, V.Selected (M.Source_Pane)).Kind = R.Fold_Row
      then
         Record_Location;
         M.Expand (V, R.Line_Of (Data, V.Selected (M.Source_Pane)).Line);
         Reload;
      end if;
   end Follow;

   procedure Jump_Change (Next, File : Boolean)
   with
     Global =>
       (Input  => (Data, Rows),
        In_Out => (V, Stack, Loading, Message, Browsing, R.State))
   is
      Row   : Tui.Text.Line_Total := 0;
      Last  : Tui.Text.Line_Total := 0;
      Found : Boolean := False;
   begin
      if File then
         Row := V.Selected (M.Tree_Pane);
         if Data.Paths /= null then
            Last :=
              Natural'Min
                (Tui.Text.Max_Lines, Natural'Max (0, Data.Paths'Last));
            for I in Data.Paths'Range loop
               if R.Path (Data, I) = M.Image (V.Scope) then
                  Row := I;
                  exit;
               end if;
            end loop;
         end if;
      else
         Row := V.Selected (M.Source_Pane);
         if Data.Landmarks /= null then
            if Next then
               for I in Data.Landmarks'Range loop
                  if Data.Landmarks (I) > Row then
                     Row := Data.Landmarks (I);
                     Found := True;
                     exit;
                  end if;
               end loop;
            else
               for I in reverse Data.Landmarks'Range loop
                  if Data.Landmarks (I) < Row then
                     Row := Data.Landmarks (I);
                     Found := True;
                     exit;
                  end if;
               end loop;
            end if;
         end if;
      end if;
      while File and then Row in 1 .. Last loop
         if Next then
            exit when Row = Last;
            Row := Row + 1;
         else
            exit when Row = 1;
            Row := Row - 1;
         end if;
         if File and then Data.Paths /= null and then Row in Data.Paths'Range
         then
            Found :=
              Data.Paths (Row).Changed
              and then R.Path (Data, Row)'Length > 0
              and then R.Path (Data, Row) (R.Path (Data, Row)'Last) /= '/';
         end if;
         exit when Found;
      end loop;
      if Found and then Row in Tui.Text.Line_Number then
         if File then
            V.Focus := M.Tree_Pane;
            V.Selected (M.Tree_Pane) := Row;
            Follow;
         else
            Place_Cursor (Row, Natural (Rows) / 3);
         end if;
      end if;
   end Jump_Change;

   --  What the recognizer needs to turn a screen cell into a document
   --  position: each pane's viewport offsets and how much document it has.
   procedure Pane_Frames (F : out Gest.Frame_Array)
   with Global => (Input => (V, Data)), Pre => F'First = 1 and then F'Last = 3
   is
      Total : Tui.Text.Line_Total;
   begin
      F := (others => (Top => 1, Left => 0, Total => 0));
      for P in M.Pane loop
         Total := 0;
         case P is
            when M.History_Pane =>
               if Data.History /= null then
                  Total := Tui.Text.Line_Count (Data.History.Idx);
               end if;

            when M.Tree_Pane    =>
               if Data.Tree /= null then
                  Total := Tui.Text.Line_Count (Data.Tree.Idx);
               end if;

            when M.Source_Pane  =>
               if Data.Source /= null then
                  Total := Tui.Text.Line_Count (Data.Source.Idx);
               end if;
         end case;
         F (Index_Of (P)) :=
           (Top   => E.Top_Line (V.Views (P)),
            Left  => E.Left_Col (V.Views (P)),
            Total => Total);
      end loop;
   end Pane_Frames;

   --  Put a committed drag on the clipboard. The bounds are re-tested here
   --  because a drag outlives the events that made it: a repository query
   --  can have replaced the document under it in between.
   procedure Copy_Selection (G : Gest.Gesture)
   with
     Global => (Input => Data, In_Out => (Message, Mouse)),
     Pre    =>
       G.Kind = Gest.Range_Committed
       and then Tui.Panes.Selection.Before_Or_Equal (G.First, G.Last)
   is
      P : constant M.Pane := Named (G.Pane);

      --  The document is reached through its own pane's branch rather than
      --  through a shared reference: an access value read out of the frame
      --  would be a move, and the frame keeps ownership.
      Total     : constant Tui.Text.Line_Total :=
        (case P is
           when M.History_Pane =>
             (if Data.History /= null
              then Tui.Text.Line_Count (Data.History.Idx)
              else 0),
           when M.Tree_Pane    =>
             (if Data.Tree /= null
              then Tui.Text.Line_Count (Data.Tree.Idx)
              else 0),
           when M.Source_Pane  =>
             (if Data.Source /= null
              then Tui.Text.Line_Count (Data.Source.Idx)
              else 0));
      Text      : Clip.Payload;
      Truncated : Boolean := False;
   begin
      if Total = 0 or else G.Last.Line > Total then
         Gest.Reset (Mouse);
         return;
      end if;
      case P is
         when M.History_Pane =>
            Clip.Extract
              (Data.History.Bytes,
               Data.History.Idx,
               G.First,
               G.Last,
               Text,
               Truncated);

         when M.Tree_Pane    =>
            Clip.Extract
              (Data.Tree.Bytes,
               Data.Tree.Idx,
               G.First,
               G.Last,
               Text,
               Truncated);

         when M.Source_Pane  =>
            Clip.Extract
              (Data.Source.Bytes,
               Data.Source.Idx,
               G.First,
               G.Last,
               Text,
               Truncated);
      end case;
      Tui.Term.Clipboard.Set (Text);
      Message :=
        M.To_Text
          (if Truncated
           then "Selection copied (truncated)"
           else "Selection copied");
   end Copy_Selection;

   --  Move a separator: the pane to its left takes the width the drag asks
   --  for and its right-hand neighbour gives up exactly that much, so the
   --  rest of the row stays where it is.
   procedure Resize_At (Left : Pan.Pane_Index; Column : Natural)
   with
     Global => (Input => (Places, Screen_Width), In_Out => Weights),
     Pre    => Left <= 2
   is
      Left_Pane  : constant M.Pane := Named (Left);
      Right_Pane : constant M.Pane := Named (Left + 1);
      Pair       : constant Natural :=
        Weights (Left_Pane) + Weights (Right_Pane);
      Start      : constant Natural := Places (Left).Start_Col;
      Wanted     : Natural;
   begin
      if Natural (Screen_Width) = 0
        or else Start = 0
        or else Column <= Start
        or else Start >= Natural (Screen_Width)
        or else Pair < 10
        or else Pair > 100
      then
         return;
      end if;
      Wanted :=
        ((Natural'Min (Column, Natural (Screen_Width)) - Start) * 100)
        / Natural (Screen_Width);
      Wanted := Natural'Max (5, Natural'Min (Pair - 5, Wanted));
      Weights (Left_Pane) := Wanted;
      Weights (Right_Pane) := Pair - Wanted;
   end Resize_At;

   --  Carry out a mouse event against the layout the painter recorded. The
   --  pane layer decides what the gesture IS; this decides what it means —
   --  a click follows the row under it, a drag reaches the clipboard, a
   --  separator drag reshapes the row.
   procedure Handle_Mouse (Event : Key_Event; Dirty : in out Boolean)
   with
     Global =>
       (Input  => (Places, Rows, Screen_Width),
        In_Out =>
          (V,
           Stack,
           Data,
           Loading,
           Message,
           Weights,
           Mouse,
           Browsing,
           R.State))
   is
      Frames : Gest.Frame_Array (1 .. 3);
      G      : Gest.Gesture;
   begin
      Pane_Frames (Frames);
      Gest.Feed
        (R            => Mouse,
         Event        => Event,
         Placements   => Places,
         Frames       => Frames,
         First_Row    => 2,        --  row 1 is the pane title
         Content_Rows => Natural (Rows),
         Focused      => Index_Of (V.Focus),
         Rules        => Mouse_Rules,
         Result       => G);

      case G.Kind is
         when Gest.Click                                 =>
            if G.Takes_Focus then
               V.Focus := Named (G.Pane);
            end if;
            if G.On_Line then
               V.Selected (Named (G.Pane)) := G.At_Line;
               if Named (G.Pane) = M.Source_Pane then
                  Sync_Cursor;
               end if;
               Follow;
            end if;

         when Gest.Range_Committed                       =>
            Copy_Selection (G);

         when Gest.Separator_Dragged                     =>
            if G.Pane <= 2 then
               Resize_At (G.Pane, G.Split_Col);
            end if;

         when Gest.Wheel                                 =>
            if G.Takes_Focus then
               V.Focus := Named (G.Pane);
            end if;
            for Step in 1 .. G.Notches loop
               Move_Selection (not G.Upward);
            end loop;

         when Gest.Range_Extended | Gest.Range_Cancelled =>
            null;

         when Gest.None                                  =>
            Dirty := False;
      end case;
   end Handle_Mouse;

   procedure On_Key (Event : Key_Event; Dirty, Quit : out Boolean) is
      Ch : Character := ASCII.NUL;
   begin
      Dirty := True;
      Quit := False;
      if Event.Kind = Char and then Event.Code <= 127 then
         Ch := Character'Val (Event.Code);
      end if;
      if Input_Mode /= No_Prompt then
         case Event.Kind is
            when Escape    =>
               Input_Mode := No_Prompt;

            when Backspace =>
               Edit.Backspace (Editor);

            when Char      =>
               Edit.Append (Editor, Event.Code);

            when Enter     =>
               if Input_Mode = File_Search then
                  E.Set_Pattern (V.Views (V.Focus), Edit.Bytes (Editor));
                  Drive (E.Find_Next);
               else
                  Record_Location;
                  case Input_Mode is
                     when Repository_Search =>
                        V.Repository_Search := Input_Text;
                        V.Focus := M.Tree_Pane;
                        V.Selected (M.Tree_Pane) := 1;

                     when Snapshot_Prompt   =>
                        M.Select_Snapshot (V, Input_Text);
                        if Edit.Length (Editor)
                          <= Git_View_Source.Max_Revision_Length
                        then
                           declare
                              Valid : Boolean;
                           begin
                              Git_View_Source.Make_Revision
                                (M.Image (Input_Text), V.History_Root, Valid);
                           end;
                        end if;

                     when Base_Prompt       =>
                        --  An empty base is the automatic one again.
                        if Edit.Length (Editor) = 0 then
                           V.Base_Choice := M.Parent_Base;
                           V.Base := M.To_Text ("");
                        else
                           M.Mark_Base (V, Input_Text);
                        end if;

                     when others            =>
                        null;
                  end case;
                  Reload;
               end if;
               Input_Mode := No_Prompt;

            when others    =>
               null;
         end case;
         return;
      end if;
      if Ch = 'q' then
         Quit := True;
         return;
      end if;
      if Event.Kind = Backspace
        or else (Event.Mods.Alt and then Event.Kind = Left)
      then
         if M.Can_Back (Stack) then
            M.Back (Stack, V);
            Browsing := False;
            Reload;
         end if;
         return;
      elsif Event.Mods.Alt and then Event.Kind = Right then
         if M.Can_Forward (Stack) then
            M.Forward (Stack, V);
            Browsing := False;
            Reload;
         end if;
         return;
      end if;
      if Event.Kind = Tab then
         Enter_Pane
           (if V.Focus = M.Source_Pane
            then M.History_Pane
            else M.Pane'Succ (V.Focus));
      elsif Event.Kind = Escape then
         --  Escape lets go of a range: the one being drawn, or else the
         --  one the history follows.
         if V.Anchor_Line > 0 then
            V.Anchor_Line := 0;
         elsif M.Has_Range (V) then
            Record_Location;
            V.Range_First := 0;
            V.Range_Last := 0;
            Reload;
         else
            Dirty := False;
         end if;
      elsif Ch = 'z' then
         V.Maximized := not V.Maximized;
      elsif Ch = 'w' or else Ch = 'i' then
         Record_Location;
         M.Select_Snapshot
           (V, M.To_Text (""), (if Ch = 'w' then M.Worktree else M.Staging));
         Reload;
      elsif Ch = 'c' or else Ch = 'b' or else Ch = '/' or else Ch = 'S' then
         Edit.Clear (Editor);
         Input_Mode :=
           (case Ch is
              when 'c'    => Snapshot_Prompt,
              when 'b'    => Base_Prompt,
              when '/'    => File_Search,
              when others => Repository_Search);
      elsif Event.Kind
            in Mouse_Press
             | Mouse_Release
             | Mouse_Motion
             | Wheel_Up
             | Wheel_Down
      then
         Handle_Mouse (Event, Dirty);
      elsif Event.Kind = Enter then
         Follow;
      elsif Event.Kind = Down or else Ch = 'j' then
         Move_Selection (True);
      elsif Event.Kind = Up or else Ch = 'k' then
         Move_Selection (False);
      elsif Event.Kind = Left or else Ch = 'h' then
         Drive (E.Col_Left);
      elsif Event.Kind = Right or else Ch = 'l' then
         Drive (E.Col_Right);
      elsif V.Focus = M.Source_Pane
        and then (Event.Kind in Page_Down | Page_Up | Home | End_Key
                  or else Ch = ' '
                  or else Ch = 'g'
                  or else Ch = 'G')
      then
         Move_Cursor
           ((if Event.Kind = Page_Down or else Ch = ' '
             then List.Sel_Page_Down
             elsif Event.Kind = Page_Up
             then List.Sel_Page_Up
             elsif Event.Kind = Home or else Ch = 'g'
             then List.Sel_Top
             else List.Sel_Bottom));
      elsif Event.Kind = Page_Down or else Ch = ' ' then
         Drive (E.Page_Down);
      elsif Event.Kind = Page_Up then
         Drive (E.Page_Up);
      elsif Event.Kind = Home or else Ch = 'g' then
         Drive (E.To_Top);
      elsif Event.Kind = End_Key or else Ch = 'G' then
         Drive (E.To_Bottom);
      elsif Ch = 'n' then
         Drive (E.Find_Next);
      elsif Ch = 'N' then
         Drive (E.Find_Prev);
      elsif Ch = '[' or else Ch = ']' then
         Step (Older => Ch = '[');
      elsif Ch = '(' or else Ch = ')' then
         Jump_Change (Ch = ')', False);
      elsif Ch = '{' or else Ch = '}' then
         Jump_Change (Ch = '}', True);
      elsif Ch = 'v' or else Ch = 'u' then
         --  The position stays on its line across the change of side:
         --  blinking between the endpoints compares the same code.
         Sync_Cursor;
         Record_Location;
         if Ch = 'v' then
            M.Blink (V);
         else
            M.Unify (V);
         end if;
         Reload;
      elsif Ch = 'e' then
         if R.Line_Of (Data, V.Selected (M.Source_Pane)).Kind = R.Fold_Row then
            Record_Location;
            M.Expand (V, R.Line_Of (Data, V.Selected (M.Source_Pane)).Line);
            Reload;
         else
            Dirty := False;
         end if;
      elsif Ch = 'E' then
         Sync_Cursor;
         Record_Location;
         M.Toggle_Folds (V);
         Reload;
      elsif Ch = 'a' then
         Record_Location;
         M.Cycle_Tree (V);
         Reload;
      elsif Ch = 'B' then
         Sync_Cursor;
         V.Blame := not V.Blame;
         Reload;
      elsif Ch = 't' or else Ch = 'T' then
         Sync_Cursor;
         Record_Location;
         V.Trace := (if Ch = 't' then M.Trace_Here else M.Trace_Parent);
         Reload;
         --  The request carries the trace; the state it returns to does
         --  not, or back would trace again.
         V.Trace := M.No_Trace;
      elsif Ch = 'm' then
         declare
            Id : constant String :=
              R.Commit_Id (Data, V.Selected (M.History_Pane));
         begin
            if Id'Length in 1 .. M.Max_Text and then M.Row_Kind (Id) = M.Commit
            then
               Sync_Cursor;
               Record_Location;
               M.Mark_Base (V, M.To_Text (Id));
               Reload;
            else
               Message :=
                 M.To_Text ("only a commit can be the base of a comparison");
            end if;
         end;
      elsif Ch = 'x' then
         Sync_Cursor;
         Record_Location;
         M.Toggle_Base (V);
         Reload;
      elsif Ch = 'V' then
         if V.Focus /= M.Source_Pane
           or else R.Line_Of (Data, V.Selected (M.Source_Pane)).Kind
                   /= R.Target_Row
         then
            Message := M.To_Text ("a range is drawn on lines of the snapshot");
         elsif V.Anchor_Line = 0 then
            Sync_Cursor;
            V.Anchor_Line := V.Cursor_Line;
         else
            Sync_Cursor;
            Record_Location;
            V.Range_Origin := V.Cursor_Origin;
            V.Range_First := Natural'Min (V.Anchor_Line, V.Cursor_Line);
            V.Range_Last := Natural'Max (V.Anchor_Line, V.Cursor_Line);
            V.Anchor_Line := 0;
            Enter_Pane (M.Source_Pane);
            Reload;
         end if;
      elsif Ch = 'F' then
         Record_Location;
         V.Directory := M.To_Text ("");
         V.Range_First := 0;
         V.Range_Last := 0;
         V.History_Filter.Path.Len := 0;
         V.Repository_Search := M.To_Text ("");
         Reload;
      elsif Ch = 'r' then
         R.Request (V, Refresh => True);
         Loading := True;
      else
         Dirty := False;
      end if;
   end On_Key;
end Git_View_Explorer;
