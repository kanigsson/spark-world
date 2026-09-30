with Git_View_Model;
with Tui.Text;

--  Repository adapter. Every question about the repository — snapshots,
--  contents, comparisons, history — is asked through the git_changes
--  library, and only the worker asks them. Documents and row identities are
--  transferred together, never reparsed from escaped presentation text.

package Git_View_Repository
  with SPARK_Mode => On, Abstract_State => State, Initializes => State
is
   package M renames Git_View_Model;
   use type Tui.Text.Doc_Ref;
   --  A row identity is a slice of its pane's name buffer rather than a
   --  text of its own: a whole-tree frame then costs the paths themselves,
   --  and no path is too long to name.
   type Row_Target is record
      First, Last : Natural := 0;
      Line        : Tui.Text.Line_Number := 1;
      Changed     : Boolean := False;
   end record;
   type Target_Array is array (Tui.Text.Line_Number range <>) of Row_Target;
   type Target_Ref is access Target_Array;
   type Name_Ref is access String;
   type Mark is (Normal, Addition, Removal, Ghost, Hunk_Header, Fold);
   type Mark_Array is array (Tui.Text.Line_Number range <>) of Mark;
   type Mark_Ref is access Mark_Array;
   --  One rendered source row per comparison span.  These are navigation
   --  data, deliberately separate from Marks: a plain presentation may have
   --  no visual change styling while retaining every hunk landmark.
   type Landmark_Array is array (Positive range <>) of Tui.Text.Line_Number;
   type Landmark_Ref is access Landmark_Array;
   --  What each source row stands for: a line of the target or of the base,
   --  counted in that side's own numbering, a folded run of unchanged lines
   --  named by its first line, or text that is no line of the file at all.
   --  This is how a position survives a change of side, of presentation or
   --  of revision: it is kept as a line, and found again among the rows.
   type Row_Kind is (Plain_Row, Target_Row, Base_Row, Fold_Row);
   type Row_Info is record
      Kind : Row_Kind := Plain_Row;
      Line : Natural := 0;
   end record;
   type Row_Info_Array is array (Tui.Text.Line_Number range <>) of Row_Info;
   type Row_Info_Ref is access Row_Info_Array;
   type Frame is record
      History, Tree, Source                           : Tui.Text.Doc_Ref;
      Commits, Paths                                  : Target_Ref;
      Commit_Names, Path_Names                        : Name_Ref;
      Marks                                           : Mark_Ref;
      Landmarks                                       : Landmark_Ref;
      Lines                                           : Row_Info_Ref;
      Resolved_Snapshot, Resolved_Base, Scope, Notice : M.Text;
      --  The source row the requested position arrived on, and the fold
      --  that had to open for it to be shown; zero when neither applies.
      Cursor_Row                                      : Tui.Text.Line_Total :=
        0;
      Opened_Fold                                     : Natural := 0;
      --  The history row that stands for the snapshot: the snapshot itself
      --  when the history lists it, otherwise the last commit before it
      --  that changed what the history follows.
      Timeline_Row                                    : M.Text;
      --  Where a trace request led. The frame is already of that place, and
      --  these name it for the navigation state.
      Traced                                          : Boolean := False;
      Traced_Snapshot, Traced_Scope                   : M.Text;
      Traced_Line                                     : Natural := 0;
   end record;
   --  The identity behind a row of the history or tree pane; an absent row
   --  names nothing rather than raising.
   function Named (Names : Name_Ref; R : Row_Target) return String
   is (if Names = null
         or else R.First not in Names'Range
         or else R.Last not in R.First - 1 .. Names'Last
       then ""
       else Names (R.First .. R.Last));
   function Commit_Id (F : Frame; Row : Tui.Text.Line_Number) return String
   is (if F.Commits = null or else Row not in F.Commits'Range
       then ""
       else Named (F.Commit_Names, F.Commits (Row)));
   function Path (F : Frame; Row : Tui.Text.Line_Number) return String
   is (if F.Paths = null or else Row not in F.Paths'Range
       then ""
       else Named (F.Path_Names, F.Paths (Row)));
   function Loaded (F : Frame) return Boolean
   is (F.History /= null and then F.Tree /= null and then F.Source /= null);
   --  What the source row Row stands for; a row outside the table names no
   --  line.
   function Line_Of (F : Frame; Row : Tui.Text.Line_Number) return Row_Info
   is (if F.Lines = null or else Row not in F.Lines'Range
       then (Kind => Plain_Row, Line => 0)
       else F.Lines (Row));
   procedure Free (F : in out Frame)
   with Global => null, Post => not Loaded (F);
   --  Synchronous entrypoint for nonterminal clients and fixture tests.
   procedure Load (V : M.View_State; F : in out Frame)
   with Global => (In_Out => State), Post => Loaded (F);
   --  Latest request wins. Poll never publishes an obsolete generation.
   procedure Request (V : M.View_State; Refresh : Boolean := False)
   with Global => (In_Out => State);
   procedure Poll (F : in out Frame; Ready : out Boolean)
   with Global => (In_Out => State), Post => (if Ready then Loaded (F));
   procedure Stop
   with Global => (In_Out => State);

   --  What the command line can ask before the explorer starts: whether a
   --  name is a file of the repository, and under which repository-relative
   --  path, and whether there is uncommitted work to open on instead of the
   --  last commit.
   procedure Locate (Name : String; Path : out M.Text; Found : out Boolean)
   with Global => (In_Out => State);
   procedure Has_Uncommitted (Dirty : out Boolean)
   with Global => (In_Out => State);
end Git_View_Repository;
