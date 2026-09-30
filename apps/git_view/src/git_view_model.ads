with Tui.Pager.Engine;
with Tui.Text;
with Git_View_Source;

--  Frontend-independent navigation state. A location is a value: restoring
--  it also restores searches, horizontal offsets, selections and filters.
--
--  Everything on screen is a projection of one state: a revision, what it
--  is compared against, a path, and a position in that path. The history
--  pane browses the revision axis, the tree the path axis and the source
--  the position axis; a comparison is an overlay on the source rather than
--  a view of its own, so clearing the base leaves the same file on screen,
--  undecorated.

package Git_View_Model
  with SPARK_Mode => On
is
   Max_Text : constant := 4_096;
   type Text is record
      Data : String (1 .. Max_Text) := (others => ' ');
      Last : Natural range 0 .. Max_Text := 0;
   end record;
   function To_Text (S : String) return Text
   with Pre => S'Length <= Max_Text;
   function Image (S : Text) return String
   is (S.Data (1 .. S.Last));

   type Snapshot_Kind is (Commit, Worktree, Staging);

   --  The uncommitted states are rows of the history pane above the
   --  commits, so they are reached by moving the selection like any other
   --  snapshot rather than by remembering a key. Their identities begin
   --  with a colon, which no object name can, so no commit is mistaken for
   --  one.
   Worktree_Row : constant String := ":worktree";
   Index_Row    : constant String := ":index";
   function Row_Kind (Id : String) return Snapshot_Kind
   is (if Id = Worktree_Row
       then Worktree
       elsif Id = Index_Row
       then Staging
       else Commit);
   --  What a history row names as a snapshot: a commit is named by its
   --  object name, the uncommitted states by their kind alone.
   function Row_Snapshot (Id : String) return String
   is (if Row_Kind (Id) = Commit then Id else "");

   --  The commit message is a row of the tree pane like a file, so reading
   --  it is one more move of the selection. Its identity begins with a byte
   --  no path can contain.
   Message_Row   : constant String := ASCII.NUL & "COMMIT_MSG";
   Message_Label : constant String := "COMMIT_MSG";
   function Is_Message (Path : String) return Boolean
   is (Path = Message_Row);
   --  A scope as it reads on a status line: the message row names itself.
   function Scope_Label (Path : String) return String
   is (if Is_Message (Path) then Message_Label else Path);
   --  A path that names a file: not the message, and not a directory row.
   function Is_File (Path : String) return Boolean
   is (Path'Length > 0
       and then not Is_Message (Path)
       and then Path (Path'Last) /= '/');

   --  What the snapshot is compared against: its first parent, a revision
   --  the reader chose, or nothing at all, which is plain browsing.
   type Base_Mode is (Parent_Base, Explicit_Base, No_Base);

   --  Which world the source shows: both interleaved, which is the unified
   --  view of a comparison, or one of its two endpoints alone. Flipping
   --  between the endpoints is a blink comparison.
   type Source_Side is (Both, Target, Base);
   type Tree_Visibility is (All_Files, Changed_Only);
   type Pane is (History_Pane, Tree_Pane, Source_Pane);

   --  The two ways back to the past from a line: the commit that last
   --  changed it where it stands, or the commit that changed it before the
   --  comparison's own change, which steps over a reformatting or a rename.
   type Trace_Request is (No_Trace, Trace_Here, Trace_Parent);

   --  Unchanged runs of a compared file are folded; these are the ones the
   --  reader opened, each named by its first line on the shown side.
   Max_Folds : constant := 32;
   type Fold_Array is array (1 .. Max_Folds) of Natural;

   type Engines is array (Pane) of Tui.Pager.Engine.Instance;
   type Selections is array (Pane) of Tui.Text.Line_Number;
   type View_State is record
      Snapshot          : Text;
      Base              : Text;
      Kind              : Snapshot_Kind := Commit;
      Base_Choice       : Base_Mode := Parent_Base;
      --  The open path.
      Scope             : Text;
      --  Set by a move along the revision axis that does not follow the
      --  open file: a path the new comparison does not list then gives way
      --  to the first one it does.
      Reseed            : Boolean := False;
      --  The subtree the tree pane scopes history to; empty for all of it.
      Directory         : Text;
      --  Which pane the history follows. The history is always the history
      --  of what is being looked at: of the tree's subtree when that pane
      --  was entered last, of the open file -- or of a range of it -- when
      --  the source was.
      Follows           : Pane := Tree_Pane;
      --  A line range of the open file, numbered in Range_Origin's version
      --  of it, whose history is walked while the source is followed.
      Range_Origin      : Text;
      Range_First       : Natural := 0;
      Range_Last        : Natural := 0;
      History_Root      : Git_View_Source.Revision;
      History_Filter    : Git_View_Source.Filters;
      Repository_Search : Text;
      Side              : Source_Side := Both;
      --  The position: a line of the open file, counted in Cursor_Origin's
      --  version of it. Zero means the first change, or the top.
      Cursor_Origin     : Text;
      Cursor_Line       : Natural := 0;
      --  Where a line range being selected started, in the same numbering.
      Anchor_Line       : Natural := 0;
      Unfolded          : Boolean := False;
      Expanded          : Fold_Array := (others => 0);
      Expanded_Count    : Natural range 0 .. Max_Folds := 0;
      Blame             : Boolean := False;
      Trace             : Trace_Request := No_Trace;
      Visibility        : Tree_Visibility := Changed_Only;
      Focus             : Pane := History_Pane;
      Views             : Engines;
      Selected          : Selections := (others => 1);
      Maximized         : Boolean := False;
   end record;

   --  The path history is walked for, empty for the whole repository, and
   --  whether a line range narrows it further.
   function Has_Range (V : View_State) return Boolean
   is (V.Follows = Source_Pane
       and then V.Range_First > 0
       and then V.Range_Last >= V.Range_First);
   function Timeline (V : View_State) return String
   is (if V.Follows = Source_Pane and then Is_File (Image (V.Scope))
       then Image (V.Scope)
       elsif V.Follows = Source_Pane
       then ""
       else Image (V.Directory));

   --  Moving along the revision axis keeps the path and the position; the
   --  panes that show them carry both over rather than resetting.
   procedure Select_Snapshot
     (V : in out View_State; Name : Text; Kind : Snapshot_Kind := Commit)
   with
     Post =>
       V.Scope = V'Old.Scope
       and then V.Cursor_Line = V'Old.Cursor_Line
       and then V.Base_Choice = V'Old.Base_Choice
       and then V.Reseed = (V'Old.Follows /= Source_Pane);
   procedure Select_Scope (V : in out View_State; Path : Text)
   with Post => V.Scope = Path and then V.Cursor_Line = 0;
   --  Giving a pane the keyboard also decides what the history follows.
   procedure Set_Focus (V : in out View_State; P : Pane)
   with
     Post =>
       V.Focus = P
       and then (if P = History_Pane
                 then V.Follows = V'Old.Follows
                 else V.Follows = P);

   procedure Mark_Base (V : in out View_State; Name : Text)
   with Post => V.Base_Choice = Explicit_Base and then V.Base = Name;
   --  No base and the automatic one alternate; an explicit base gives way
   --  to none, since that is what clearing it asks for.
   procedure Toggle_Base (V : in out View_State)
   with
     Post =>
       V.Base_Choice
       = (if V'Old.Base_Choice = No_Base then Parent_Base else No_Base);
   procedure Blink (V : in out View_State)
   with Post => V.Side = (if V'Old.Side = Base then Target else Base);
   procedure Unify (V : in out View_State)
   with Post => V.Side = Both;
   procedure Cycle_Tree (V : in out View_State);
   procedure Toggle_Folds (V : in out View_State)
   with Post => V.Unfolded /= V'Old.Unfolded and then V.Expanded_Count = 0;
   procedure Expand (V : in out View_State; Fold : Natural)
   with Post => V.Expanded_Count >= V'Old.Expanded_Count;
   function Is_Expanded (V : View_State; Fold : Natural) return Boolean
   is (V.Unfolded
       or else (for some I in 1 .. V.Expanded_Count => V.Expanded (I) = Fold));

   --  The order a changed file is best reviewed in: interfaces first, then
   --  the code behind them, then the tests that exercise it.
   subtype Review_Rank_Value is Natural range 0 .. 2;
   function Review_Rank (Path : String) return Review_Rank_Value;

   --  Bounded navigation history; when full the oldest entry is evicted.
   Stack_Capacity : constant := 128;
   type Navigation is private;
   procedure Push (N : in out Navigation; V : View_State);
   procedure Back (N : in out Navigation; V : in out View_State);
   procedure Forward (N : in out Navigation; V : in out View_State);
   function Can_Back (N : Navigation) return Boolean;
   function Can_Forward (N : Navigation) return Boolean;

   --  Shared overlay arithmetic, including Git's zero-length deletion anchor.
   function In_Range (Line, First, Count : Natural) return Boolean
   is (Line >= First and then Line - First < Count);
   function Deletion_Anchor (First, Count : Natural) return Natural
   is (if Count = 0 and then First < Natural'Last then First + 1 else First);
   function In_Context
     (Line, First, Count : Natural; Context : Natural := 3) return Boolean;
private
   type Locations is array (1 .. Stack_Capacity) of View_State;
   type Navigation is record
      Past, Future             : Locations;
      Past_Count, Future_Count : Natural range 0 .. Stack_Capacity := 0;
   end record;
end Git_View_Model;
