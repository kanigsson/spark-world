with Ada.Calendar;
with Ada.Containers.Indefinite_Ordered_Sets;
with Ada.Containers.Indefinite_Ordered_Maps;
with Ada.Containers.Vectors;
with Ada.Directories;
with Ada.Exceptions;
with Ada.Strings.Fixed;
with Ore.Images;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Git_Changes;
with Git_Changes.Blame;
with Git_Changes.Contents;
with Git_Changes.History;
with Git_Changes.Repositories;
with Git_Changes.Revisions;
with Git_Changes.Snapshots;
with Git_View_Source;

package body Git_View_Repository
  with SPARK_Mode => Off
is
   package G renames Git_Changes;
   use type G.Change_Kind;
   use type M.Snapshot_Kind;
   use type M.Source_Side;
   use type M.Base_Mode;
   use type M.Trace_Request;
   use type M.Tree_Visibility;
   use type Ada.Containers.Count_Type;
   LF              : constant Character := ASCII.LF;
   NUL             : constant Character := ASCII.NUL;
   Repository_Root : Unbounded_String;
   --  Listings, histories, and search results of a large repository run well
   --  past the library's default output limit; content keeps its default.
   Query_Options   : constant G.Capture_Options :=
     (Max_Output_Bytes => 64 * 1024 * 1024, others => <>);
   package Strings is new Ada.Containers.Vectors (Positive, Unbounded_String);
   package Targets is new Ada.Containers.Vectors (Positive, Row_Target);
   package Marks is new Ada.Containers.Vectors (Positive, Mark);
   package Infos is new Ada.Containers.Vectors (Positive, Row_Info);
   package Landmark_Rows is new
     Ada.Containers.Vectors (Positive, Tui.Text.Line_Number);
   package Paths is new Ada.Containers.Indefinite_Ordered_Sets (String);
   package Change_Maps is new
     Ada.Containers.Indefinite_Ordered_Maps (String, Natural);
   type Buffer_Ref is access Tui.Text.Buffer;
   procedure Release is new
     Ada.Unchecked_Deallocation (Tui.Text.Buffer, Buffer_Ref);
   procedure Release is new
     Ada.Unchecked_Deallocation (Target_Array, Target_Ref);
   procedure Release is new Ada.Unchecked_Deallocation (String, Name_Ref);
   procedure Release is new Ada.Unchecked_Deallocation (Mark_Array, Mark_Ref);
   procedure Release is new
     Ada.Unchecked_Deallocation (Landmark_Array, Landmark_Ref);
   procedure Release is new
     Ada.Unchecked_Deallocation (Row_Info_Array, Row_Info_Ref);

   --  Every repository query reports failure the same way; the frame builder
   --  turns the exception into a notice rather than checking each call.
   procedure Check (Error : G.Error_Info) is
   begin
      if not G.Success (Error) then
         raise Program_Error with G.Detail (Error);
      end if;
   end Check;

   function Bounded (S : String) return M.Text is
   begin
      if S'Length > M.Max_Text then
         raise Constraint_Error with "path or revision exceeds 4096 bytes";
      end if;
      return M.To_Text (S);
   end Bounded;

   function Split (S : String; Separator : Character) return Strings.Vector is
      R     : Strings.Vector;
      First : Positive := S'First;
   begin
      for I in S'Range loop
         if S (I) = Separator then
            R.Append (To_Unbounded_String (S (First .. I - 1)));
            First := I + 1;
         end if;
      end loop;
      if First <= S'Last then
         R.Append (To_Unbounded_String (S (First .. S'Last)));
      end if;
      return R;
   end Split;

   --  Escape control bytes in labels only. Raw identities remain in Targets.
   function Label (S : String) return String is
      R : Unbounded_String;
   begin
      for C of S loop
         case C is
            when ASCII.LF  =>
               Append (R, "\n");

            when ASCII.CR  =>
               Append (R, "\r");

            when ASCII.HT  =>
               Append (R, "\t");

            when ASCII.ESC =>
               Append (R, "\e");

            when others    =>
               if Character'Pos (C) < 32 or else C = ASCII.DEL then
                  Append (R, '?');
               else
                  Append (R, C);
               end if;
         end case;
      end loop;
      return To_String (R);
   end Label;

   --  Commit dates occupy a fixed six columns so that the subject always
   --  starts at the same place: day and month within the current year, month
   --  and abbreviated year before it. An unexpected shape is passed through.
   Current_Year : constant Natural :=
     Natural (Ada.Calendar.Year (Ada.Calendar.Clock));
   Month_Names  : constant array (1 .. 12) of String (1 .. 3) :=
     ("Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec");
   function Compact_Date (S : String) return String is
      F           : constant Natural := S'First;
      Year, Month : Natural;
   begin
      if S'Length /= 10 or else S (F + 4) /= '-' or else S (F + 7) /= '-' then
         return S;
      end if;
      Year := Natural'Value (S (F .. F + 3));
      Month := Natural'Value (S (F + 5 .. F + 6));
      if Month not in Month_Names'Range then
         return S;
      elsif Year = Current_Year then
         return Month_Names (Month) & " " & S (F + 8 .. F + 9);
      else
         return Month_Names (Month) & "'" & S (F + 2 .. F + 3);
      end if;
   exception
      when others =>
         return S;
   end Compact_Date;

   --  The staging buffer is heap allocated: a document-sized stack object
   --  overflows the loader task on large sources and long histories.
   function Doc (S : String) return Tui.Text.Doc_Ref is
      B : Buffer_Ref := new Tui.Text.Buffer (1 .. S'Length);
      R : Tui.Text.Doc_Ref;
   begin
      for I in B.all'Range loop
         B (I) := Character'Pos (S (S'First + I - 1));
      end loop;
      R := Tui.Text.New_Document (B.all);
      Release (B);
      return R;
   end Doc;

   procedure Free (F : in out Frame) is
   begin
      Tui.Text.Free (F.History);
      Tui.Text.Free (F.Tree);
      Tui.Text.Free (F.Source);
      Release (F.Commits);
      Release (F.Paths);
      Release (F.Marks);
      Release (F.Landmarks);
      Release (F.Lines);
      Release (F.Commit_Names);
      Release (F.Path_Names);
      F.Cursor_Row := 0;
      F.Opened_Fold := 0;
      F.Traced := False;
   end Free;

   --  The two uncommitted snapshots name themselves where a commit is named
   --  by its object name; no object name can be mistaken for either.
   Worktree_Identity : constant String := "worktree";
   Index_Identity    : constant String := "index";

   Cached_Changes                             : G.Change_Set;
   --  What a snapshot compared against nothing has to say: nothing. Plain
   --  browsing is this comparison, not a different code path.
   Empty_Changes                              : G.Change_Set;
   Cached_Base, Cached_Target                 : Unbounded_String;
   Cache_Valid                                : Boolean := False;
   Cached_Log_Key                             : Unbounded_String;
   Cached_Log                                 : G.History.Log;
   Cached_Tree_Key                            : Unbounded_String;
   Cached_Tree                                : G.Snapshots.Inventory;
   Cached_Content_Key, Cached_Content         : Unbounded_String;
   Cached_Message_Key, Cached_Message         : Unbounded_String;
   Cached_Message_Author, Cached_Message_Date : Unbounded_String;

   --  Opening a repository and resolving a revision each cost their own git
   --  processes, and one keystroke asks most of the same questions as the
   --  one before it. What is kept here is what the reader has not asked to
   --  have reread; asking for a refresh drops all of it.
   --
   --  That holds for the uncommitted snapshots too. A working tree can
   --  change under the reader where a commit cannot, but rereading it on
   --  every frame turns each move of the cursor into a full comparison, a
   --  listing and a walk -- a dozen git processes to answer a question only
   --  about which file to show. The uncommitted states are therefore read
   --  when they are first opened and kept until the reader asks for them
   --  again, which is what the refresh key is for.
   Cached_Repo                          : G.Repository;
   Repository_Open                      : Boolean := False;
   Cached_Commit_Key, Cached_Commit     : Unbounded_String;
   Cached_Parent_Key, Cached_Parent     : Unbounded_String;
   Cached_Identity_Key, Cached_Identity : Unbounded_String;
   Cached_Start_Key, Cached_Start       : Unbounded_String;

   --  Each pane is kept rendered, together with the row identities it was
   --  rendered with: the history text depends on the walk alone and the
   --  tree text on the comparison alone, so moving the scope within one
   --  comparison rebuilds neither — only the source.
   Cached_History_Text, Cached_History_Names              : Unbounded_String;
   Cached_History_Rows                                    : Targets.Vector;
   Cached_History_Ids                                     : Paths.Set;
   Cached_Uncommitted_Rows_Known                          : Boolean := False;
   Cached_Worktree_Row, Cached_Index_Row                  : Boolean := False;
   Cached_Worktree_Paths, Cached_Index_Paths              : Paths.Set;
   Cached_Rows_Key                                        : Unbounded_String;
   Cached_Tree_Text, Cached_Tree_Names, Cached_Tree_Scope : Unbounded_String;
   Cached_Tree_Rows                                       : Targets.Vector;
   Cached_Tree_Listed                                     : Paths.Set;
   Cached_Inventory, Cached_Untracked                     : Paths.Set;
   Cached_Timeline_Key, Cached_Timeline_Row               : Unbounded_String;

   --  Carrying a position from one revision to another asks Git to compare
   --  the two for one path; stepping through history asks the same question
   --  again for every frame drawn at the destination.
   Cached_Map_Key          : Unbounded_String;
   Cached_Map              : G.Change_Set;
   Cached_Target_Blame_Key : Unbounded_String;
   Cached_Target_Blame     : G.Blame.Annotation;
   Cached_Base_Blame_Key   : Unbounded_String;
   Cached_Base_Blame       : G.Blame.Annotation;

   --  Everything derived from the repository, dropped together: the worker
   --  calls this for a refresh, and Load when it finds a different
   --  repository under the same process.
   procedure Forget_Repository is
   begin
      Cache_Valid := False;
      Cached_Commit_Key := Null_Unbounded_String;
      Cached_Parent_Key := Null_Unbounded_String;
      Cached_Identity_Key := Null_Unbounded_String;
      Cached_Start_Key := Null_Unbounded_String;
      Cached_Log_Key := Null_Unbounded_String;
      Cached_Tree_Key := Null_Unbounded_String;
      Cached_Rows_Key := Null_Unbounded_String;
      Cached_Content_Key := Null_Unbounded_String;
      Cached_Message_Key := Null_Unbounded_String;
      Cached_Timeline_Key := Null_Unbounded_String;
      Cached_Map_Key := Null_Unbounded_String;
      Cached_Target_Blame_Key := Null_Unbounded_String;
      Cached_Base_Blame_Key := Null_Unbounded_String;
      Cached_Uncommitted_Rows_Known := False;
   end Forget_Repository;

   --  Append one row identity to a pane's name buffer, which the frame
   --  hands out as the slice the row names.
   procedure Add_Name
     (Pool    : in out Unbounded_String;
      Rows    : in out Targets.Vector;
      Name    : String;
      Line    : Tui.Text.Line_Number := 1;
      Changed : Boolean := False) is
   begin
      Append (Pool, Name);
      Rows.Append
        (Row_Target'
           (First   => Length (Pool) - Name'Length + 1,
            Last    => Length (Pool),
            Line    => Line,
            Changed => Changed));
   end Add_Name;

   procedure Publish_Rows
     (Target : out Target_Ref;
      Names  : out Name_Ref;
      Rows   : Targets.Vector;
      Pool   : Unbounded_String) is
   begin
      Names := new String'(To_String (Pool));
      Target := new Target_Array (1 .. Natural (Rows.Length));
      for I in Target'Range loop
         Target (I) := Rows (I);
      end loop;
   end Publish_Rows;

   ---------------------------------------------------------------------------
   --  The comparison a frame is about
   --
   --  Established before anything is drawn, because a trace request moves
   --  the frame somewhere else first and needs the comparison it starts
   --  from to find out where.
   ---------------------------------------------------------------------------

   Repo            : G.Repository;
   --  What the snapshot and the base are, as the comparison names them. An
   --  empty Base is plain browsing: the snapshot is compared with nothing.
   Target, Base    : Unbounded_String;
   Base_Identity   : Unbounded_String;
   Shot            : G.Snapshots.Snapshot;
   Changes_By_Path : Change_Maps.Map;

   function Change (Path : String) return Natural
   is (if Changes_By_Path.Contains (Path) then Changes_By_Path (Path) else 0);

   --  The synthetic history rows describe two different categories: HEAD to
   --  index is staged work, while index to worktree is unstaged work. Git's
   --  diff inventory does not contain untracked paths, so a worktree with
   --  only untracked files also needs its snapshot listing. Like the other
   --  mutable snapshot data, these answers are retained until an explicit
   --  refresh.
   procedure Ensure_Uncommitted_Rows is
      Status_Changes : G.Change_Set;
      Inventory      : G.Snapshots.Inventory;
      Error          : G.Error_Info;
   begin
      if Cached_Uncommitted_Rows_Known then
         return;
      end if;

      G.Capture
        (Repo,
         G.Tree_To_Index ("HEAD"),
         Query_Options,
         Changes => Status_Changes,
         Error   => Error);
      Check (Error);
      Cached_Index_Row := G.File_Count (Status_Changes) > 0;
      Cached_Index_Paths.Clear;
      Cached_Worktree_Paths.Clear;
      for I in 1 .. G.File_Count (Status_Changes) loop
         for Side in G.Side loop
            if G.Has_Path (Status_Changes, I, Side) then
               Cached_Index_Paths.Include (G.Path (Status_Changes, I, Side));
            end if;
         end loop;
      end loop;

      G.Capture
        (Repo,
         G.Index_To_Worktree,
         Query_Options,
         Changes => Status_Changes,
         Error   => Error);
      Check (Error);
      Cached_Worktree_Row := G.File_Count (Status_Changes) > 0;
      --  The working tree compares with HEAD, so what is staged is part of
      --  its changes too.
      Cached_Worktree_Paths := Cached_Index_Paths;
      for I in 1 .. G.File_Count (Status_Changes) loop
         for Side in G.Side loop
            if G.Has_Path (Status_Changes, I, Side) then
               Cached_Worktree_Paths.Include
                 (G.Path (Status_Changes, I, Side));
            end if;
         end loop;
      end loop;
      G.Snapshots.List
        (Repo,
         G.Snapshots.Worktree,
         Include_Untracked => True,
         Options           => Query_Options,
         Result            => Inventory,
         Error             => Error);
      Check (Error);
      for I in 1 .. G.Snapshots.Count (Inventory) loop
         if G.Snapshots.Is_Untracked (Inventory, I) then
            Cached_Worktree_Row := True;
            Cached_Worktree_Paths.Include (G.Snapshots.Path (Inventory, I));
         end if;
      end loop;
      Cached_Uncommitted_Rows_Known := True;
   end Ensure_Uncommitted_Rows;

   --  Whether uncommitted work that changed Changed touches Scope: the path
   --  itself, or anything under it when it names a directory. An empty
   --  scope is the whole repository.
   function Touches (Changed : Paths.Set; Scope : String) return Boolean is
   begin
      if Scope'Length = 0 then
         return not Changed.Is_Empty;
      end if;
      for Path of Changed loop
         if Path = Scope
           or else (Scope (Scope'Last) = '/'
                    and then Path'Length > Scope'Length
                    and then Path (Path'First .. Path'First + Scope'Length - 1)
                             = Scope)
         then
            return True;
         end if;
      end loop;
      return False;
   end Touches;

   procedure Open_Repository is
      Error : G.Error_Info;
      Root  : Unbounded_String;
   begin
      --  Opening runs several git queries of its own, and the process works
      --  in one directory for its whole life: the handle is worth keeping.
      if not Repository_Open then
         G.Repositories.Open (".", Cached_Repo, Error);
         Check (Error);
         Root := To_Unbounded_String (G.Root_Path (Cached_Repo));
         if Root /= Repository_Root then
            Forget_Repository;
            Repository_Root := Root;
         end if;
         Repository_Open := True;
      end if;
      Repo := Cached_Repo;
   end Open_Repository;

   procedure Prepare (V : M.View_State) is
      Error : G.Error_Info;
   begin
      Open_Repository;
      Ensure_Uncommitted_Rows;
      --  Every query runs relative to the repository root, even when the
      --  program was launched in a subdirectory: the handle carries the
      --  root, so the process working directory is never changed.
      if V.Kind = M.Commit then
         declare
            Spec : constant String :=
              (if V.Snapshot.Last = 0 then "HEAD" else M.Image (V.Snapshot));
         begin
            if Cached_Commit_Key /= Spec then
               G.Revisions.Resolve_Commit (Repo, Spec, Cached_Commit, Error);
               Check (Error);
               Cached_Commit_Key := To_Unbounded_String (Spec);
            end if;
         end;
         Target := Cached_Commit;
         Shot := G.Snapshots.Tree (To_String (Target));
      elsif V.Kind = M.Worktree then
         Target := To_Unbounded_String (Worktree_Identity);
         Shot := G.Snapshots.Worktree;
      else
         Target := To_Unbounded_String (Index_Identity);
         Shot := G.Snapshots.Index;
      end if;
      case V.Base_Choice is
         when M.No_Base       =>
            Base := Null_Unbounded_String;

         when M.Explicit_Base =>
            Base := To_Unbounded_String (M.Image (V.Base));

         when M.Parent_Base   =>
            if V.Kind /= M.Commit then
               Base := To_Unbounded_String ("HEAD");
            elsif Cached_Parent_Key = Target then
               Base := Cached_Parent;
            else
               --  A root commit has no parent to compare against; the empty
               --  tree makes its own content the whole change.
               declare
                  Found : Boolean;
               begin
                  G.Revisions.First_Parent
                    (Repo, To_String (Target), Base, Found, Error);
                  Check (Error);
                  if not Found then
                     G.Revisions.Empty_Tree (Repo, Base, Error);
                     Check (Error);
                  end if;
                  Cached_Parent_Key := Target;
                  Cached_Parent := Base;
               end;
            end if;
      end case;
      if Length (Base) = 0 then
         Cached_Changes := Empty_Changes;
         Cached_Base := Base;
         Cached_Target := Target;
         Cache_Valid := True;
      elsif not Cache_Valid
        or else Cached_Base /= Base
        or else Cached_Target /= Target
      then
         declare
            Comparison : constant G.Comparison :=
              (case V.Kind is
                 when M.Commit   =>
                   G.Tree_To_Tree (To_String (Base), To_String (Target)),
                 when M.Staging  => G.Tree_To_Index (To_String (Base)),
                 when M.Worktree => G.Tree_To_Worktree (To_String (Base)));
         begin
            Cache_Valid := False;
            G.Capture
              (Repo, Comparison, Changes => Cached_Changes, Error => Error);
            Check (Error);
            Cached_Base := Base;
            Cached_Target := Target;
            Cache_Valid := True;
         end;
      end if;
      Changes_By_Path.Clear;
      for I in 1 .. G.File_Count (Cached_Changes) loop
         for Side in G.Side loop
            if G.Has_Path (Cached_Changes, I, Side) then
               Changes_By_Path.Include (G.Path (Cached_Changes, I, Side), I);
            end if;
         end loop;
      end loop;
      if Length (Base) = 0 then
         Base_Identity := Null_Unbounded_String;
      else
         if Cached_Identity_Key /= Base then
            G.Revisions.Resolve
              (Repo, To_String (Base), Cached_Identity, Error);
            Check (Error);
            Cached_Identity_Key := Base;
         end if;
         Base_Identity := Cached_Identity;
      end if;
   end Prepare;

   --  The path a compared file had on the base side, which a rename makes
   --  different from the one it has in the snapshot.
   function Base_Path (Path : String) return String is
      File : constant Natural := Change (Path);
   begin
      if File > 0 and then G.Has_Path (Cached_Changes, File, G.Old_Side) then
         return G.Path (Cached_Changes, File, G.Old_Side);
      end if;
      return Path;
   end Base_Path;

   --  Where a line of Path in revision From lies in revision To. Either end
   --  may be a tree, the index or the working tree, and Git compares the
   --  two for that one path. Zero when the other end has no such line, or
   --  when the question cannot be answered.
   function Carry
     (From, To : String; Path : String; Line : Positive) return Natural
   is
      function Is_Tree (Name : String) return Boolean
      is (Name /= Worktree_Identity and then Name /= Index_Identity);

      Error      : G.Error_Info;
      Comparison : G.Comparison;
      From_Side  : G.Side := G.Old_Side;
      Key        : constant Unbounded_String :=
        To_Unbounded_String (From & NUL & To & NUL & Path);
   begin
      if From = To then
         return Line;
      elsif From'Length = 0 or else To'Length = 0 then
         return 0;
      end if;
      if Is_Tree (From) and then Is_Tree (To) then
         Comparison := G.Tree_To_Tree (From, To);
      elsif Is_Tree (From) and then To = Index_Identity then
         Comparison := G.Tree_To_Index (From);
      elsif From = Index_Identity and then Is_Tree (To) then
         Comparison := G.Tree_To_Index (To);
         From_Side := G.New_Side;
      elsif Is_Tree (From) then
         Comparison := G.Tree_To_Worktree (From);
      elsif Is_Tree (To) then
         Comparison := G.Tree_To_Worktree (To);
         From_Side := G.New_Side;
      elsif From = Index_Identity then
         Comparison := G.Index_To_Worktree;
      else
         Comparison := G.Index_To_Worktree;
         From_Side := G.New_Side;
      end if;
      if Cached_Map_Key /= Key then
         G.Capture
           (Repo,
            Comparison,
            Pathspecs => (1 => To_Unbounded_String (Path)),
            Options   => G.Default_Options,
            Changes   => Cached_Map,
            Error     => Error);
         if not G.Success (Error) then
            Cached_Map_Key := Null_Unbounded_String;
            return 0;
         end if;
         Cached_Map_Key := Key;
      end if;
      return G.Map_Path_Line (Cached_Map, Path, Line, From_Side).Line;
   end Carry;

   --  Who last changed each line of Path in Snapshot, kept under both so
   --  that scrolling a file does not ask twice.
   procedure Annotate
     (Snapshot : G.Snapshots.Snapshot;
      Identity : String;
      Path     : String;
      Key      : in out Unbounded_String;
      Result   : in out G.Blame.Annotation;
      Ok       : out Boolean)
   is
      Wanted : constant Unbounded_String :=
        To_Unbounded_String (Identity & NUL & Path);
      Error  : G.Error_Info;
   begin
      Ok := True;
      if Key = Wanted then
         return;
      end if;
      G.Blame.Load (Repo, Snapshot, Path, Query_Options, Result, Error);
      Ok := G.Success (Error);
      Key := (if Ok then Wanted else Null_Unbounded_String);
   end Annotate;

   function Blame_Snapshot (Identity : String) return G.Snapshots.Snapshot
   is (if Identity = Worktree_Identity
       then G.Snapshots.Worktree
       elsif Identity = Index_Identity
       then G.Snapshots.Index
       else G.Snapshots.Tree (Identity));

   --  Carry out a trace request: find the commit that last changed the line
   --  under the cursor -- where it stands, or on the base side before the
   --  comparison's own change -- and move the navigation state there, onto
   --  the same line in that commit's version of the file. Notice says why
   --  when the state stays where it was.
   procedure Retrace
     (V      : in out M.View_State;
      Moved  : out Boolean;
      Notice : out Unbounded_String)
   is
      Path     : constant String := M.Image (V.Scope);
      Origin   : constant String := M.Image (V.Cursor_Origin);
      Line     : Natural := V.Cursor_Line;
      On_Base  : Boolean := False;
      Identity : Unbounded_String;
      Named    : Unbounded_String;
      Notes    : G.Blame.Annotation;
      Error    : G.Error_Info;
   begin
      Moved := False;
      Notice := Null_Unbounded_String;
      if not M.Is_File (Path) or else Line = 0 then
         Notice := To_Unbounded_String ("no line under the cursor to trace");
         return;
      end if;
      if Length (Base) > 0 and then Origin = To_String (Base_Identity) then
         On_Base := True;
      elsif Origin /= To_String (Target) then
         Line := Carry (Origin, To_String (Target), Path, Line);
      end if;
      if V.Trace = M.Trace_Parent and then not On_Base then
         if Length (Base) = 0 then
            Notice :=
              To_Unbounded_String
                ("nothing is compared: there is no earlier side to trace");
            return;
         end if;
         if Line > 0 then
            Line :=
              G.Map_Path_Line (Cached_Changes, Path, Line, G.New_Side).Line;
         end if;
         On_Base := True;
      end if;
      if Line = 0 then
         Notice :=
           To_Unbounded_String ("the line has no counterpart to trace");
         return;
      end if;
      if On_Base then
         Identity := Base;
         Named := To_Unbounded_String (Base_Path (Path));
      else
         Identity := Target;
         Named := To_Unbounded_String (Path);
      end if;
      G.Blame.Load
        (Repo,
         Blame_Snapshot (To_String (Identity)),
         To_String (Named),
         Query_Options,
         Notes,
         Error);
      if not G.Success (Error) then
         Notice := To_Unbounded_String ("cannot trace: " & G.Detail (Error));
         return;
      elsif Line > G.Blame.Count (Notes) then
         Notice := To_Unbounded_String ("the line has no history to trace");
         return;
      elsif G.Blame.Is_Uncommitted (Notes, Line) then
         Notice := To_Unbounded_String ("the line is not committed yet");
         return;
      end if;
      declare
         Commit : constant String := G.Blame.Commit_Id (Notes, Line);
      begin
         V.Snapshot := Bounded (Commit);
         V.Kind := M.Commit;
         V.Base_Choice := M.Parent_Base;
         V.Base := M.To_Text ("");
         V.Scope := Bounded (G.Blame.Original_Path (Notes, Line));
         V.Cursor_Origin := Bounded (Commit);
         V.Cursor_Line := G.Blame.Original_Line (Notes, Line);
         V.Anchor_Line := 0;
         V.Range_First := 0;
         V.Range_Last := 0;
         V.Reseed := False;
         V.Side := M.Both;
         V.Expanded_Count := 0;
         Moved := True;
      end;
   end Retrace;

   --  Listing a whole snapshot costs a query proportional to the repository
   --  rather than to the comparison, so it is asked for only when a
   --  question actually needs it: the complete tree, a working tree's
   --  untracked files, or a path the comparison never mentions. One frame
   --  asks twice -- once to lay out the tree pane, once to place the open
   --  file -- and both are about the same snapshot, so the listing is kept
   --  under the snapshot it describes.
   procedure Ensure_Inventory (Kind : M.Snapshot_Kind) is
      Error : G.Error_Info;
   begin
      if Target = Cached_Tree_Key then
         return;
      end if;
      G.Snapshots.List
        (Repo,
         Shot,
         Include_Untracked => Kind = M.Worktree,
         Options           => Query_Options,
         Result            => Cached_Tree,
         Error             => Error);
      Check (Error);
      Cached_Tree_Key := Target;
      Cached_Inventory.Clear;
      Cached_Untracked.Clear;
      for I in 1 .. G.Snapshots.Count (Cached_Tree) loop
         Cached_Inventory.Include (G.Snapshots.Path (Cached_Tree, I));
         if G.Snapshots.Is_Untracked (Cached_Tree, I) then
            Cached_Untracked.Include (G.Snapshots.Path (Cached_Tree, I));
         end if;
      end loop;
   end Ensure_Inventory;

   --  The fixed width of the blame column: an abbreviated object name and a
   --  date, or what stands in for them.
   Blame_Width : constant := 19;

   procedure Build (V : M.View_State; F : in out Frame) is
      Error            : G.Error_Info;
      --  Paths the comparison removes: they belong to the tree, which lists
      --  them as base-only, but not to the snapshot, which no longer has
      --  them to show.
      Removed_Paths    : Paths.Set;
      Source_Marks     : Marks.Vector;
      Source_Lines     : Infos.Vector;
      Source_Landmarks : Landmark_Rows.Vector;
      S                : Unbounded_String;
      Scope            : Unbounded_String :=
        To_Unbounded_String (M.Image (V.Scope));
      --  The open path gave way to the new comparison's first file, so the
      --  position that came with it names nothing here.
      Reseeded         : Boolean := False;
      --  The history is scoped to anything narrower than the repository.
      Scoped           : Boolean := False;
      Filter           : G.History.Filter;
      Visibility       : constant M.Tree_Visibility :=
        (if Length (Base) = 0 then M.All_Files else V.Visibility);
      --  The closest source row before a requested position that no row
      --  carries exactly.
      Best_Row         : Natural := 0;

      function In_Snapshot (Path : String) return Boolean is
      begin
         if Removed_Paths.Contains (Path) then
            return False;
         end if;
         --  A path the comparison names is in the snapshot by construction.
         if Change (Path) > 0 then
            return True;
         end if;
         Ensure_Inventory (V.Kind);
         return Cached_Inventory.Contains (Path);
      end In_Snapshot;

      procedure Add_Row
        (Path, Display : String;
         Changed       : Boolean;
         Line          : Tui.Text.Line_Number := 1) is
      begin
         Append (Cached_Tree_Text, Display & LF);
         Add_Name (Cached_Tree_Names, Cached_Tree_Rows, Path, Line, Changed);
         Cached_Tree_Listed.Include (Path);
      end Add_Row;

      --  The file last drawn is worth keeping: scrolling one file re-asks
      --  for it on every frame.
      function Content (Path : String) return String is
         Value : Unbounded_String;
         Local : G.Error_Info;
         Key   : constant Unbounded_String := Target & ":" & Path;
      begin
         if Cached_Content_Key /= Key then
            G.Snapshots.Load
              (Repo,
               Shot,
               Path,
               Query_Options,
               Content => Value,
               Error   => Local);
            Check (Local);
            Cached_Content := Value;
            Cached_Content_Key := Key;
         end if;
         return To_String (Cached_Content);
      end Content;

      procedure Emit
        (Value : String;
         Kind  : Mark := Normal;
         Info  : Row_Info := (Kind => Plain_Row, Line => 0)) is
      begin
         Append (S, Value & LF);
         Source_Marks.Append (Kind);
         Source_Lines.Append (Info);
      end Emit;

      --  The commit message, read as the commit's own account of itself:
      --  the object name, who wrote it and when, then the message indented
      --  the way Git's own log shows it.
      procedure Render_Message is
         Local : G.Error_Info;
      begin
         if V.Kind /= M.Commit then
            Emit
              ("[no commit message] "
               & (if V.Kind = M.Worktree then "working tree" else "index"));
            return;
         end if;
         if Cached_Message_Key /= Target then
            G.History.Describe
              (Repo,
               To_String (Target),
               Query_Options,
               Author  => Cached_Message_Author,
               Date    => Cached_Message_Date,
               Message => Cached_Message,
               Error   => Local);
            Check (Local);
            Cached_Message_Key := Target;
         end if;
         Emit ("commit " & To_String (Target), Hunk_Header);
         Emit ("Author: " & Label (To_String (Cached_Message_Author)));
         Emit ("Date:   " & Label (To_String (Cached_Message_Date)));
         Emit ("");
         for Line of Split (To_String (Cached_Message), LF) loop
            --  Indented the way Git's own log shows a message, except that a
            --  blank line stays blank rather than carrying the indent.
            Emit
              (if Length (Line) = 0
               then ""
               else "    " & Label (To_String (Line)));
         end loop;
      end Render_Message;

      procedure Render_Source is
         Path                     : constant String := To_String (Scope);
         File                     : constant Natural := Change (Path);
         Whole_Added              : constant Boolean :=
           Cached_Untracked.Contains (Path);
         Old_Content, New_Content : Unbounded_String;
         Old_Lines, New_Lines     : Strings.Vector;
         Number_Width             : Positive := 1;
         Span_Total               : Natural := 0;
         Target_Notes             : Boolean := False;
         Base_Notes               : Boolean := False;
         --  The requested position in the rows' own terms, and the closest
         --  row before it should no row carry it exactly.
         Wanted                   : Row_Info := (Kind => Plain_Row, Line => 0);

         function Gutter (Sign : Character; Line : Natural) return String is
            Text : constant String :=
              (if Line = 0 then "" else Ore.Images.Decimal (Line));
         begin
            return
              Sign
              & ' '
              & String'(1 .. Number_Width - Text'Length => ' ')
              & Text
              & " | ";
         end Gutter;

         function Width_For (Count : Natural) return Positive
         is (Ore.Images.Decimal (Natural'Max (1, Count))'Length);

         function Side_First (P : G.Changed_Span) return Natural
         is (if V.Side = M.Base then P.Old_First else P.New_First);

         function Side_Count (P : G.Changed_Span) return Natural
         is (if V.Side = M.Base then P.Old_Count else P.New_Count);

         function Side_Anchor (P : G.Changed_Span) return Natural
         is (M.Deletion_Anchor (Side_First (P), Side_Count (P)));

         function Near_Change (Line : Natural) return Boolean is
         begin
            for J in 1 .. G.Span_Count (Cached_Changes, File) loop
               declare
                  P : constant G.Changed_Span :=
                    G.Span (Cached_Changes, File, J);
               begin
                  if M.In_Context (Line, Side_Anchor (P), Side_Count (P)) then
                     return True;
                  end if;
               end;
            end loop;
            return False;
         end Near_Change;

         function Deleted_Base_Line (Line : Natural) return Boolean is
         begin
            if File = 0 then
               return False;
            end if;
            for J in 1 .. G.Span_Count (Cached_Changes, File) loop
               declare
                  P : constant G.Changed_Span :=
                    G.Span (Cached_Changes, File, J);
               begin
                  if M.In_Range (Line, P.Old_First, P.Old_Count) then
                     return True;
                  end if;
               end;
            end loop;
            return False;
         end Deleted_Base_Line;

         procedure Add_Landmark (Row : Natural) is
         begin
            Source_Landmarks.Append
              (Tui.Text.Line_Number
                 (Natural'Max (1, Natural'Min (Tui.Text.Max_Lines, Row))));
         end Add_Landmark;

         --  Who last changed a line, in a fixed-width column ahead of the
         --  gutter. It carries no '|', which is where the gutter ends.
         function Annotation (Info : Row_Info) return String is
            Blank : constant String (1 .. Blame_Width) := (others => ' ');

            function Note
              (Notes : G.Blame.Annotation; Line : Positive) return String
            is
               Id   : constant String := G.Blame.Commit_Id (Notes, Line);
               Date : constant String := G.Blame.Author_Date (Notes, Line);
               Text : constant String :=
                 (if G.Blame.Is_Uncommitted (Notes, Line)
                  then "not committed yet"
                  else
                    Id (Id'First .. Id'First + Natural'Min (6, Id'Length - 1))
                    & " "
                    & Date);
            begin
               return
                 Text
                   (Text'First
                    .. Text'First + Natural'Min (Text'Length, Blame_Width) - 1)
                 & Blank
                     (1
                      .. Blame_Width - Natural'Min (Text'Length, Blame_Width));
            end Note;
         begin
            if not V.Blame then
               return "";
            elsif Info.Kind = Target_Row
              and then Target_Notes
              and then Info.Line in 1 .. G.Blame.Count (Cached_Target_Blame)
            then
               return Note (Cached_Target_Blame, Info.Line) & " ";
            elsif Info.Kind = Base_Row
              and then Base_Notes
              and then Info.Line in 1 .. G.Blame.Count (Cached_Base_Blame)
            then
               return Note (Cached_Base_Blame, Info.Line) & " ";
            end if;
            return Blank & " ";
         end Annotation;

         --  One line of the file, with the position it stands for.
         procedure Line_Row (Text : String; Kind : Mark; Info : Row_Info) is
         begin
            Emit (Annotation (Info) & Text, Kind, Info);
            if Info.Kind = Wanted.Kind and then Info.Line <= Wanted.Line then
               if Info.Line = Wanted.Line and then F.Cursor_Row = 0 then
                  F.Cursor_Row := Natural (Source_Marks.Length);
               elsif F.Cursor_Row = 0 then
                  Best_Row := Natural (Source_Marks.Length);
               end if;
            end if;
         end Line_Row;

         --  Where the requested position is among the rows about to be
         --  drawn: carried to this snapshot when it names another, and
         --  across the comparison when it names the side not shown.
         procedure Resolve_Wanted is
            Origin : constant String := M.Image (V.Cursor_Origin);
            Line   : Natural := V.Cursor_Line;
            Kind   : Row_Kind := Target_Row;
         begin
            if Line = 0 or else Reseeded then
               return;
            end if;
            if Origin'Length = 0 or else Origin = To_String (Target) then
               null;
            elsif Length (Base) > 0 and then Origin = To_String (Base_Identity)
            then
               Kind := Base_Row;
            else
               Line := Carry (Origin, To_String (Target), Path, Line);
            end if;
            if Line > 0
              and then Kind = Base_Row
              and then V.Side /= M.Base
              and then not (V.Side = M.Both and then Deleted_Base_Line (Line))
            then
               Line :=
                 G.Map_Path_Line
                   (Cached_Changes, Base_Path (Path), Line, G.Old_Side)
                   .Line;
               Kind := Target_Row;
            elsif Line > 0 and then Kind = Target_Row and then V.Side = M.Base
            then
               Line :=
                 G.Map_Path_Line (Cached_Changes, Path, Line, G.New_Side).Line;
               Kind := Base_Row;
            end if;
            if Line > 0 then
               Wanted := (Kind => Kind, Line => Line);
            end if;
         end Resolve_Wanted;

         Span_Index    : Positive := 1;
         Line_Total    : Natural := 0;
         Whole_Changed : Boolean := False;
         Shown         : Row_Kind := Target_Row;
         Skip_Through  : Natural := 0;
      begin
         if Path'Length = 0 then
            Emit ("Select a file in the tree.");
            return;
         end if;
         if M.Is_Message (Path) then
            Render_Message;
            return;
         end if;
         if File > 0 then
            if G.Is_Submodule (Cached_Changes, File) then
               Emit ("[submodule] " & Label (Path));
               return;
            elsif G.Is_Binary (Cached_Changes, File) then
               Emit ("[binary file] " & Label (Path));
               return;
            end if;
            if G.Content_Available (Cached_Changes, File, G.Old_Side) then
               G.Contents.Load
                 (Cached_Changes, File, G.Old_Side, Old_Content, Error);
               Check (Error);
            end if;
            Span_Total := G.Span_Count (Cached_Changes, File);
         end if;

         if V.Blame then
            if V.Kind /= M.Staging and then In_Snapshot (Path) then
               Annotate
                 (Shot,
                  To_String (Target),
                  Path,
                  Cached_Target_Blame_Key,
                  Cached_Target_Blame,
                  Target_Notes);
            end if;
            if Length (Base) > 0
              and then V.Side /= M.Target
              and then File > 0
              and then G.Content_Available (Cached_Changes, File, G.Old_Side)
            then
               Annotate
                 (G.Snapshots.Tree (To_String (Base)),
                  To_String (Base),
                  Base_Path (Path),
                  Cached_Base_Blame_Key,
                  Cached_Base_Blame,
                  Base_Notes);
            end if;
            if not Target_Notes and then not Base_Notes then
               F.Notice := Bounded ("no blame for this snapshot");
            end if;
         end if;
         Resolve_Wanted;

         if File > 0 and then G.File_Kind (Cached_Changes, File) = G.Deleted
         then
            Old_Lines := Split (To_String (Old_Content), LF);
            if V.Side = M.Target then
               Emit ("[absent in target] " & Label (Path));
               Add_Landmark (1);
               return;
            end if;
            Number_Width := Width_For (Natural (Old_Lines.Length));
            for L in 1 .. Natural (Old_Lines.Length) loop
               if V.Side = M.Both then
                  Line_Row
                    (Gutter ('-', 0) & To_String (Old_Lines (L)),
                     Ghost,
                     (Kind => Base_Row, Line => L));
               else
                  Line_Row
                    (Gutter ('-', L) & To_String (Old_Lines (L)),
                     Removal,
                     (Kind => Base_Row, Line => L));
               end if;
            end loop;
            Add_Landmark (1);
            return;
         end if;

         if not In_Snapshot (Path) then
            Emit ("[absent in snapshot] " & Label (Path));
            return;
         end if;
         New_Content := To_Unbounded_String (Content (Path));
         if Ada.Strings.Fixed.Index (To_String (New_Content), "" & NUL) > 0
         then
            Emit ("[binary file] " & Label (Path));
            return;
         end if;
         Old_Lines := Split (To_String (Old_Content), LF);
         New_Lines := Split (To_String (New_Content), LF);
         if File = 0 then
            --  A path absent from the comparison is identical at both
            --  endpoints. Avoid a second repository query for the base.
            Old_Lines := New_Lines;
         elsif V.Side = M.Base
           and then not G.Content_Available (Cached_Changes, File, G.Old_Side)
         then
            Emit ("[content unavailable in base] " & Label (Path));
            return;
         end if;

         if (Whole_Added
             or else (File > 0
                      and then G.File_Kind (Cached_Changes, File) = G.Added))
           and then V.Side = M.Base
         then
            Emit ("[absent in base] " & Label (Path));
            Add_Landmark (1);
            return;
         end if;

         Line_Total :=
           (if V.Side = M.Base
            then Natural (Old_Lines.Length)
            else Natural (New_Lines.Length));
         Shown := (if V.Side = M.Base then Base_Row else Target_Row);
         Whole_Changed :=
           Whole_Added
           or else (File > 0
                    and then V.Side /= M.Base
                    and then G.File_Kind (Cached_Changes, File) = G.Added);
         Number_Width := Width_For (Line_Total);
         if Whole_Changed and then Span_Total = 0 then
            Add_Landmark (1);
         end if;

         declare
            --  Which lines of the shown side are within reach of a change.
            --  The others fold, unless the file has no change to be near,
            --  in which case there is nothing to fold towards.
            Folding : constant Boolean :=
              File > 0
              and then Span_Total > 0
              and then not Whole_Changed
              and then not V.Unfolded;
            Near    : array (1 .. Line_Total) of Boolean := (others => True);
         begin
            if Folding then
               for L in Near'Range loop
                  Near (L) := Near_Change (L);
               end loop;
            end if;

            for L in 1 .. Line_Total + 1 loop
               --  Spans are sorted; walk once, keeping the overlay linear in
               --  file size plus number of spans. A zero-line range on the
               --  selected side still has an anchor, including at EOF.
               while Span_Index <= Span_Total loop
                  declare
                     P      : constant G.Changed_Span :=
                       G.Span (Cached_Changes, File, Span_Index);
                     Anchor : constant Natural := Side_Anchor (P);
                  begin
                     exit when
                       Anchor >= L
                       or else M.In_Range (L, Side_First (P), Side_Count (P));
                     Span_Index := Span_Index + 1;
                  end;
               end loop;

               if Span_Index <= Span_Total then
                  declare
                     P : constant G.Changed_Span :=
                       G.Span (Cached_Changes, File, Span_Index);
                  begin
                     if Side_Anchor (P) = L then
                        Add_Landmark
                          ((if V.Side = M.Both and then P.Old_Count > 0
                            then Natural (Source_Marks.Length) + 1
                            elsif L > Line_Total
                            then Natural (Source_Marks.Length)
                            else Natural (Source_Marks.Length) + 1));
                        if V.Side = M.Both and then P.Old_Count > 0 then
                           for O in
                             P.Old_First .. P.Old_First + P.Old_Count - 1
                           loop
                              if O in 1 .. Natural (Old_Lines.Length) then
                                 Line_Row
                                   (Gutter ('-', 0)
                                    & To_String (Old_Lines (O)),
                                    Ghost,
                                    (Kind => Base_Row, Line => O));
                              end if;
                           end loop;
                        end if;
                     end if;
                  end;
               end if;

               --  The first line of an unchanged run far from any change
               --  decides for the whole run: a fold row stands in for it,
               --  unless the reader opened it, it is a single line, or the
               --  position arriving here lies inside it.
               if L <= Line_Total
                 and then L > Skip_Through
                 and then not Near (L)
                 and then (L = 1 or else Near (L - 1))
               then
                  declare
                     Last     : Natural := L;
                     Holds_It : Boolean;
                  begin
                     while Last < Line_Total and then not Near (Last + 1) loop
                        Last := Last + 1;
                     end loop;
                     Holds_It :=
                       Wanted.Kind = Shown and then Wanted.Line in L .. Last;
                     if Holds_It and then not M.Is_Expanded (V, L) then
                        F.Opened_Fold := L;
                     elsif Last > L and then not M.Is_Expanded (V, L) then
                        Emit
                          ("  ... "
                           & Ore.Images.Decimal (Last - L + 1)
                           & " unchanged lines",
                           Fold,
                           (Kind => Fold_Row, Line => L));
                        Skip_Through := Last;
                     end if;
                  end;
               end if;

               if L <= Line_Total and then L > Skip_Through then
                  declare
                     Changed : constant Boolean :=
                       Whole_Changed
                       or else (Span_Index <= Span_Total
                                and then M.In_Range
                                           (L,
                                            Side_First
                                              (G.Span
                                                 (Cached_Changes,
                                                  File,
                                                  Span_Index)),
                                            Side_Count
                                              (G.Span
                                                 (Cached_Changes,
                                                  File,
                                                  Span_Index))));
                  begin
                     Line_Row
                       (Gutter
                          ((if not Changed
                            then ' '
                            elsif V.Side = M.Base
                            then '-'
                            else '+'),
                           L)
                        & (if V.Side = M.Base
                           then To_String (Old_Lines (L))
                           else To_String (New_Lines (L))),
                        (if Changed
                         then (if V.Side = M.Base then Removal else Addition)
                         else Normal),
                        (Kind => Shown, Line => L));
                  end;
               end if;
            end loop;
         end;
         if Length (S) = 0 then
            Emit ("[empty file]");
         end if;
      end Render_Source;

      Timeline_Path : constant String := M.Timeline (V);
   begin
      F.Resolved_Snapshot := Bounded (To_String (Target));
      F.Resolved_Base := Bounded (To_String (Base_Identity));
      if Length (Base) > 0 and then G.Is_Stale (Cached_Changes) then
         F.Notice :=
           Bounded ("comparison changed during capture; press r to refresh");
      else
         F.Notice := Bounded ("");
      end if;
      declare
         Source                    : Git_View_Source.Filters renames
           V.History_Filter;
         Key                       : Unbounded_String;
         Show_Worktree, Show_Index : Boolean;
      begin
         Filter.Topological := True;
         Filter.All_Refs := Source.All_Refs;
         Filter.First_Parent := Source.First_Parent;
         if Source.Author.Len > 0 then
            Filter.Author :=
              To_Unbounded_String (Git_View_Source.Image (Source.Author));
         end if;
         if Source.Since.Len > 0 then
            Filter.Since :=
              To_Unbounded_String (Git_View_Source.Image (Source.Since));
         end if;
         if Source.Until_Date.Len > 0 then
            Filter.Until_Date :=
              To_Unbounded_String (Git_View_Source.Image (Source.Until_Date));
         end if;
         if Source.Message.Len > 0 then
            Filter.Message :=
              To_Unbounded_String (Git_View_Source.Image (Source.Message));
         end if;
         if V.History_Root.Len > 0 then
            Filter.Start :=
              To_Unbounded_String (Git_View_Source.Image (V.History_Root));
         end if;
         if M.Has_Range (V) and then Timeline_Path'Length > 0 then
            --  A range is drawn in one version of the file and walked from
            --  the tip of the history, so it is carried there first.
            declare
               Spec     : constant String :=
                 (if Length (Filter.Start) = 0
                  then "HEAD"
                  else To_String (Filter.Start));
               Origin   : constant String := M.Image (V.Range_Origin);
               From, To : Natural;
            begin
               if Cached_Start_Key /= Spec then
                  G.Revisions.Resolve_Commit (Repo, Spec, Cached_Start, Error);
                  Check (Error);
                  Cached_Start_Key := To_Unbounded_String (Spec);
               end if;
               From :=
                 Carry
                   (Origin,
                    To_String (Cached_Start),
                    Timeline_Path,
                    V.Range_First);
               To :=
                 Carry
                   (Origin,
                    To_String (Cached_Start),
                    Timeline_Path,
                    V.Range_Last);
               if From > 0 and then To >= From then
                  Filter.Range_Path := To_Unbounded_String (Timeline_Path);
                  Filter.Range_First := From;
                  Filter.Range_Last := To;
               else
                  Filter.Pathspec := To_Unbounded_String (Timeline_Path);
                  F.Notice :=
                    Bounded
                      ("the range is not in the history's tip; "
                       & "showing the whole file's history");
               end if;
            end;
         elsif Timeline_Path'Length > 0 then
            Filter.Pathspec := To_Unbounded_String (Timeline_Path);
         elsif Source.Path.Len > 0 then
            Filter.Pathspec :=
              To_Unbounded_String (Git_View_Source.Image (Source.Path));
         end if;
         Scoped :=
           Length (Filter.Pathspec) > 0 or else G.History.Has_Range (Filter);
         --  A walk is worth reusing only while every input to it is the one
         --  it was made with; NUL cannot occur in any of them.
         Key :=
           Filter.Start
           & NUL
           & Filter.Author
           & NUL
           & Filter.Since
           & NUL
           & Filter.Until_Date
           & NUL
           & Filter.Message
           & NUL
           & Filter.Pathspec
           & NUL
           & Filter.Range_Path
           & NUL
           & Filter.Range_First'Image
           & Filter.Range_Last'Image
           & Filter.All_Refs'Image
           & Filter.First_Parent'Image;
         if Key /= Cached_Log_Key then
            G.History.Load
              (Repo,
               Filter,
               Query_Options,
               Result => Cached_Log,
               Error  => Error);
            Check (Error);
            Cached_Log_Key := Key;
            Cached_Timeline_Key := Null_Unbounded_String;
            Cached_History_Text := Null_Unbounded_String;
            Cached_History_Names := Null_Unbounded_String;
            Cached_History_Rows.Clear;
            Cached_History_Ids.Clear;
            --  Uncommitted snapshots head the list only when their own
            --  category has content. This avoids a duplicate worktree row
            --  for staged-only changes and dead rows in a clean checkout. A
            --  scoped history lists them only when that content touches
            --  what it follows.
            declare
               Scope : constant String :=
                 (if G.History.Has_Range (Filter)
                  then To_String (Filter.Range_Path)
                  else To_String (Filter.Pathspec));
            begin
               Show_Worktree :=
                 Cached_Worktree_Row
                 and then Touches (Cached_Worktree_Paths, Scope);
               Show_Index :=
                 Cached_Index_Row and then Touches (Cached_Index_Paths, Scope);
            end;
            if Show_Worktree then
               Add_Name
                 (Cached_History_Names, Cached_History_Rows, M.Worktree_Row);
               Append
                 (Cached_History_Text,
                  "  [worktree] uncommitted changes" & LF);
            end if;
            if Show_Index then
               Add_Name
                 (Cached_History_Names, Cached_History_Rows, M.Index_Row);
               Append
                 (Cached_History_Text, "  [index]    staged changes" & LF);
            end if;
            for I in 1 .. G.History.Count (Cached_Log) loop
               declare
                  Refs : constant String :=
                    G.History.References (Cached_Log, I);
               begin
                  Add_Name
                    (Cached_History_Names,
                     Cached_History_Rows,
                     G.History.Commit_Id (Cached_Log, I));
                  Cached_History_Ids.Include
                    (G.History.Commit_Id (Cached_Log, I));
                  --  The subject is the field the reader scans for, so it comes
                  --  before the decorations: refs are long, rare, and repeated on
                  --  the status line, and are the right thing to lose first when
                  --  the pane is narrow.
                  Append
                    (Cached_History_Text,
                     (if G.History.Is_Merge (Cached_Log, I)
                      then "M "
                      else "  ")
                     & Label
                         (G.History.Abbreviated (Cached_Log, I)
                          & " "
                          & Compact_Date
                              (G.History.Commit_Date (Cached_Log, I))
                          & " "
                          & G.History.Subject (Cached_Log, I)
                          & (if Refs'Length = 0
                             then ""
                             else " (" & Refs & ")"))
                     & " [parents: "
                     & G.History.Parents (Cached_Log, I)
                     & "]"
                     & LF);
               end;
            end loop;
         end if;
      end;

      --  The history row that stands for the snapshot. A scoped history
      --  lists only the commits that changed what it follows, and a
      --  snapshot between two of them shows the version the older one made.
      if V.Kind = M.Worktree then
         F.Timeline_Row := Bounded (M.Worktree_Row);
      elsif V.Kind = M.Staging then
         F.Timeline_Row := Bounded (M.Index_Row);
      elsif Cached_History_Ids.Contains (To_String (Target)) or else not Scoped
      then
         F.Timeline_Row := Bounded (To_String (Target));
      else
         if Cached_Timeline_Key /= Target then
            declare
               Before : G.History.Filter := Filter;
               Log    : G.History.Log;
            begin
               Before.Start := Target;
               Before.All_Refs := False;
               Before.Max_Count := 1;
               if G.History.Has_Range (Filter) then
                  --  The range is numbered in the tip's version; in the
                  --  snapshot's, it may sit elsewhere.
                  declare
                     From : constant Natural :=
                       Carry
                         (To_String (Cached_Start),
                          To_String (Target),
                          Timeline_Path,
                          Filter.Range_First);
                     To   : constant Natural :=
                       Carry
                         (To_String (Cached_Start),
                          To_String (Target),
                          Timeline_Path,
                          Filter.Range_Last);
                  begin
                     Before.Range_First := From;
                     Before.Range_Last := To;
                     if From = 0 or else To < From then
                        Before.Range_Path := Null_Unbounded_String;
                        Before.Pathspec := To_Unbounded_String (Timeline_Path);
                     end if;
                  end;
               end if;
               G.History.Load (Repo, Before, Query_Options, Log, Error);
               Check (Error);
               Cached_Timeline_Row :=
                 (if G.History.Count (Log) > 0
                  then To_Unbounded_String (G.History.Commit_Id (Log, 1))
                  else Target);
               Cached_Timeline_Key := Target;
            end;
         end if;
         F.Timeline_Row := Bounded (To_String (Cached_Timeline_Row));
      end if;

      --  A working tree or an index is listed whatever the reader asked to
      --  see: its untracked files are part of the snapshot, and the tree
      --  pane shows them among the changes. A commit has no untracked files
      --  to list, and must not inherit the ones a working tree left behind.
      if V.Kind = M.Commit then
         Cached_Untracked.Clear;
      else
         Ensure_Inventory (V.Kind);
      end if;
      for I in 1 .. G.File_Count (Cached_Changes) loop
         if G.File_Kind (Cached_Changes, I) = G.Deleted then
            Removed_Paths.Include (G.Path (Cached_Changes, I, G.Old_Side));
         end if;
      end loop;
      declare
         --  What the tree shows depends on the comparison, the visibility
         --  and the snapshot search — never on which file is open — so the
         --  pane survives every move of the scope within one comparison.
         Key          : constant Unbounded_String :=
           Target
           & NUL
           & Base
           & NUL
           & To_Unbounded_String (V.Kind'Image)
           & NUL
           & To_Unbounded_String (Visibility'Image)
           & NUL
           & To_Unbounded_String (M.Image (V.Repository_Search));
         Displayed    : Paths.Set;
         Dirs         : Paths.Set;
         Changed_Dirs : Paths.Set;

         procedure List_Path (Path : String) is
            C         : constant Natural := Change (Path);
            Untracked : constant Boolean := Cached_Untracked.Contains (Path);
            Badge     : constant String :=
              (if C = 0
               then (if Untracked then "?" else " ")
               else
                 (case G.File_Kind (Cached_Changes, C) is
                    when G.Added        => "A",
                    when G.Deleted      => "D",
                    when G.Renamed      => "R",
                    when G.Copied       => "C",
                    when G.Type_Changed => "T",
                    when others         => "M"));
         begin
            if Visibility = M.All_Files or else C > 0 or else Untracked then
               if Visibility /= M.Changed_Only then
                  for I in Path'Range loop
                     if Path (I) = '/'
                       and then not Dirs.Contains (Path (1 .. I))
                     then
                        Dirs.Include (Path (1 .. I));
                        Add_Row
                          (Path (1 .. I),
                           (if Changed_Dirs.Contains (Path (1 .. I))
                            then "M "
                            else "  ")
                           & Label (Path (1 .. I)),
                           Changed_Dirs.Contains (Path (1 .. I)));
                     end if;
                  end loop;
               end if;
               Add_Row
                 (Path, Badge & " " & Label (Path), C > 0 or else Untracked);
               if Length (Cached_Tree_Scope) = 0 then
                  Cached_Tree_Scope := To_Unbounded_String (Path);
               end if;
            end if;
         end List_Path;
      begin
         if Key /= Cached_Rows_Key then
            Cached_Rows_Key := Key;
            Cached_Tree_Text := Null_Unbounded_String;
            Cached_Tree_Names := Null_Unbounded_String;
            Cached_Tree_Scope := Null_Unbounded_String;
            Cached_Tree_Rows.Clear;
            Cached_Tree_Listed.Clear;
            --  A commit says in its own words what it is for, and that is
            --  read before its files: the message heads the tree as a row of
            --  its own. The uncommitted states have no message to show.
            if V.Kind = M.Commit then
               Add_Row
                 (M.Message_Row, "  " & M.Message_Label, Changed => False);
            end if;
            if Visibility = M.All_Files then
               Ensure_Inventory (V.Kind);
               Displayed := Cached_Inventory;
            else
               --  Only the comparison is on show, and it names its own paths:
               --  the snapshot need not be listed at all.
               for I in 1 .. G.File_Count (Cached_Changes) loop
                  --  A rename is one row under the name the snapshot has it
                  --  under, as it is when the whole tree is listed.
                  Displayed.Include
                    (G.Path
                       (Cached_Changes,
                        I,
                        (if G.Has_Path (Cached_Changes, I, G.New_Side)
                         then G.New_Side
                         else G.Old_Side)));
               end loop;
               Displayed.Union (Cached_Untracked);
            end if;
            Displayed.Union (Removed_Paths);
            for I in 1 .. G.File_Count (Cached_Changes) loop
               declare
                  Which : constant G.Side :=
                    (if G.Has_Path (Cached_Changes, I, G.New_Side)
                     then G.New_Side
                     else G.Old_Side);
                  Path  : constant String := G.Path (Cached_Changes, I, Which);
               begin
                  for J in Path'Range loop
                     if Path (J) = '/' then
                        Changed_Dirs.Include (Path (1 .. J));
                     end if;
                  end loop;
               end;
            end loop;
            if Visibility = M.Changed_Only then
               --  The changes alone are listed in the order they are best
               --  reviewed in, rather than alphabetically: what a change
               --  promises before how it keeps the promise, and the tests
               --  last.
               for Rank in M.Review_Rank_Value loop
                  for Path of Displayed loop
                     if M.Review_Rank (Path) = Rank then
                        List_Path (Path);
                     end if;
                  end loop;
               end loop;
            else
               for Path of Displayed loop
                  List_Path (Path);
               end loop;
            end if;
            if V.Repository_Search.Last > 0 then
               Cached_Tree_Text := Null_Unbounded_String;
               Cached_Tree_Names := Null_Unbounded_String;
               Cached_Tree_Rows.Clear;
               Cached_Tree_Listed.Clear;
               --  Search the actual snapshot, including unchanged tracked files.
               declare
                  Matches : G.Snapshots.Match_List;
               begin
                  G.Snapshots.Search
                    (Repo,
                     Shot,
                     M.Image (V.Repository_Search),
                     Query_Options,
                     Result => Matches,
                     Error  => Error);
                  Check (Error);
                  for I in 1 .. G.Snapshots.Count (Matches) loop
                     declare
                        Path : constant String :=
                          G.Snapshots.Path (Matches, I);
                        Line : constant Positive :=
                          G.Snapshots.Line (Matches, I);
                     begin
                        Add_Row
                          (Path,
                           Label (Path)
                           & ":"
                           & Ore.Images.Decimal (Line)
                           & ": "
                           & Label (G.Snapshots.Text (Matches, I)),
                           Change (Path) > 0,
                           Tui.Text.Line_Number'Min
                             (Line, Tui.Text.Line_Number'Last));
                     end;
                  end loop;
               end;
               if Cached_Tree_Rows.Is_Empty then
                  Append
                    (Cached_Tree_Text, "[no snapshot search matches]" & LF);
               end if;
            end if;
         end if;
      end;
      --  A move along the revision axis that does not follow the open file
      --  keeps it only while the new comparison still lists it.
      if V.Reseed
        and then Length (Scope) > 0
        and then not M.Is_Message (To_String (Scope))
        and then not Cached_Tree_Listed.Contains (To_String (Scope))
      then
         Scope := Cached_Tree_Scope;
         Reseeded := True;
      end if;
      if Length (Scope) = 0 then
         Scope := Cached_Tree_Scope;
      end if;
      --  A comparison with no file to open still has something to say when
      --  the snapshot is a commit: its message.
      if Length (Scope) = 0
        and then V.Kind = M.Commit
        and then not Cached_Tree_Rows.Is_Empty
      then
         Scope := To_Unbounded_String (M.Message_Row);
      end if;
      F.Scope := Bounded (To_String (Scope));
      begin
         Render_Source;
      exception
         when E : others =>
            S := Null_Unbounded_String;
            Source_Marks.Clear;
            Source_Lines.Clear;
            Source_Landmarks.Clear;
            F.Cursor_Row := 0;
            F.Opened_Fold := 0;
            Best_Row := 0;
            Emit
              ("[content unavailable] "
               & Label (Ada.Exceptions.Exception_Message (E)));
      end;
      F.History := Doc (To_String (Cached_History_Text));
      F.Tree := Doc (To_String (Cached_Tree_Text));
      F.Source := Doc (To_String (S));
      Publish_Rows
        (F.Commits, F.Commit_Names, Cached_History_Rows, Cached_History_Names);
      Publish_Rows
        (F.Paths, F.Path_Names, Cached_Tree_Rows, Cached_Tree_Names);
      F.Marks := new Mark_Array (1 .. Natural (Source_Marks.Length));
      for I in F.Marks'Range loop
         F.Marks (I) := Source_Marks (I);
      end loop;
      F.Lines := new Row_Info_Array (1 .. Natural (Source_Lines.Length));
      for I in F.Lines'Range loop
         F.Lines (I) := Source_Lines (I);
      end loop;
      F.Landmarks :=
        new Landmark_Array (1 .. Natural (Source_Landmarks.Length));
      for I in F.Landmarks'Range loop
         F.Landmarks (I) := Source_Landmarks (I);
      end loop;
      --  A position that no row carries arrives on the closest one before
      --  it; no position at all arrives on the first change, or the top.
      if F.Cursor_Row = 0 then
         F.Cursor_Row :=
           (if Best_Row > 0
            then Best_Row
            elsif F.Landmarks'Length > 0
            then F.Landmarks (F.Landmarks'First)
            else 1);
      end if;
   end Build;

   procedure Load (V : M.View_State; F : in out Frame) is
      Wanted : M.View_State := V;
      Moved  : Boolean := False;
      Notice : Unbounded_String;
   begin
      Free (F);
      Prepare (Wanted);
      if Wanted.Trace /= M.No_Trace then
         Retrace (Wanted, Moved, Notice);
         Wanted.Trace := M.No_Trace;
         if Moved then
            Prepare (Wanted);
         end if;
      end if;
      Build (Wanted, F);
      if Moved then
         F.Traced := True;
         F.Traced_Snapshot := Bounded (To_String (Target));
         F.Traced_Scope := F.Scope;
         F.Traced_Line := Wanted.Cursor_Line;
      end if;
      if Length (Notice) > 0 then
         F.Notice := Bounded (To_String (Notice));
      end if;
   exception
      when E : others =>
         --  A frame abandoned halfway may have left a half-built pane
         --  behind its own key; none of it is trusted after that.
         Forget_Repository;
         Free (F);
         F.Notice := Bounded ("repository request failed");
         F.History := Doc ("");
         F.Tree := Doc ("");
         F.Source :=
           Doc ("[git error] " & Label (Ada.Exceptions.Exception_Message (E)));
   end Load;

   type Generation is mod 2**64;
   protected Mailbox is
      procedure Submit (V : M.View_State; Refresh : Boolean);
      procedure Take
        (V                   : out M.View_State;
         Id                  : out Generation;
         Have, Done, Refresh : out Boolean);
      procedure Publish (F : in out Frame; Id : Generation);
      procedure Receive (F : in out Frame; Ready : out Boolean);
      procedure Close;
   private
      Query                        : M.View_State;
      Serial                       : Generation := 0;
      Pending, Finished, Available : Boolean := False;
      Invalidate                   : Boolean := False;
      Result                       : Frame;
   end Mailbox;
   protected body Mailbox is
      procedure Submit (V : M.View_State; Refresh : Boolean) is
      begin
         Query := V;
         Serial := Serial + 1;
         Pending := True;
         Invalidate := Invalidate or else Refresh;
         Free (Result);
         Available := False;
      end Submit;
      procedure Take
        (V                   : out M.View_State;
         Id                  : out Generation;
         Have, Done, Refresh : out Boolean) is
      begin
         V := Query;
         Id := Serial;
         Have := Pending;
         Pending := False;
         Done := Finished;
         Refresh := Invalidate;
         Invalidate := False;
      end Take;
      procedure Publish (F : in out Frame; Id : Generation) is
      begin
         if Id = Serial and then not Finished then
            Free (Result);
            Result := F;
            F := (others => <>);
            Available := True;
         else
            Free (F);
         end if;
      end Publish;
      procedure Receive (F : in out Frame; Ready : out Boolean) is
      begin
         Ready := Available;
         if Ready then
            Free (F);
            F := Result;
            Result := (others => <>);
            Available := False;
         end if;
      end Receive;
      procedure Close is
      begin
         Finished := True;
         Free (Result);
      end Close;
   end Mailbox;
   task type Worker_Task;
   type Worker_Ref is access Worker_Task;
   Worker : Worker_Ref;
   task body Worker_Task is
      V                   : M.View_State;
      Id                  : Generation;
      Have, Done, Refresh : Boolean;
      F                   : Frame;
   begin
      loop
         Mailbox.Take (V, Id, Have, Done, Refresh);
         exit when Done;
         if Have then
            if Refresh then
               Forget_Repository;
               Repository_Open := False;
            end if;
            Load (V, F);
            Mailbox.Publish (F, Id);
         else
            delay 0.02;
         end if;
      end loop;
      Free (F);
   end Worker_Task;
   procedure Request (V : M.View_State; Refresh : Boolean := False) is
   begin
      if Worker = null then
         Worker := new Worker_Task;
      end if;
      Mailbox.Submit (V, Refresh);
   end Request;
   procedure Poll (F : in out Frame; Ready : out Boolean) is
   begin
      Mailbox.Receive (F, Ready);
   end Poll;
   procedure Stop is
   begin
      Mailbox.Close;
   end Stop;

   procedure Locate (Name : String; Path : out M.Text; Found : out Boolean) is
   begin
      Path := M.To_Text ("");
      Found := False;
      if not Ada.Directories.Exists (Name)
        or else not Ada.Directories."="
                      (Ada.Directories.Kind (Name),
                       Ada.Directories.Ordinary_File)
      then
         return;
      end if;
      Open_Repository;
      declare
         Full : constant String := Ada.Directories.Full_Name (Name);
         Root : constant String := G.Root_Path (Repo) & "/";
      begin
         if Full'Length > Root'Length
           and then Full (Full'First .. Full'First + Root'Length - 1) = Root
           and then Full'Length - Root'Length <= M.Max_Text
         then
            Path := M.To_Text (Full (Full'First + Root'Length .. Full'Last));
            Found := True;
         end if;
      end;
   exception
      when others =>
         Found := False;
   end Locate;

   procedure Has_Uncommitted (Dirty : out Boolean) is
   begin
      Open_Repository;
      Ensure_Uncommitted_Rows;
      Dirty := Cached_Worktree_Row or else Cached_Index_Row;
   exception
      when others =>
         Dirty := False;
   end Has_Uncommitted;
end Git_View_Repository;
