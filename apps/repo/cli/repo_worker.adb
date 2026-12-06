with Repo_Edit_IO;
with Patch_Trees;
with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Exceptions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Git_Changes;           use Git_Changes;
with Git_Changes.Contents;
with Git_Changes.JSON;
with Git_Changes.Repositories;
with Git_Changes.Revisions;
with Git_Changes.Snapshots;
with GNAT.SHA256;
with Repo_Text;             use Repo_Text;
with Text_File_IO;

procedure Repo_Worker is
   package S renames Git_Changes.Snapshots;
   use type S.Entry_Kind;
   Repo                          : Repository;
   Error                         : Error_Info;
   Invalid, Stale, Limit_Reached : exception;

   procedure Check is
   begin
      if Code (Error) = Content_Changed then
         raise Stale with Detail (Error);
      end if;
      if not Git_Changes.Success (Error) then
         raise Invalid with Operation (Error) & ": " & Detail (Error);
      end if;
   end Check;

   function Snapshot (Name : String) return S.Snapshot is
      Identity : Unbounded_String;
   begin
      if Name = "worktree" then
         return S.Worktree;
      elsif Name = "index" then
         return S.Index;
      end if;
      Git_Changes.Revisions.Resolve (Repo, Name & "^{tree}", Identity, Error);
      Check;
      return S.Tree (To_String (Identity));
   end Snapshot;

   function Endpoint (State : S.Snapshot) return String
   is (case S.Kind (State) is
         when Tree_Endpoint     => S.Revision (State),
         when Index_Endpoint    => "index",
         when Worktree_Endpoint => "worktree");

   procedure Compare (Base, Target : String; Changes : out Change_Set) is
      Options      : Capture_Options := Default_Options;
      Base_Id, Tip : Unbounded_String;
      Request      : Comparison;
   begin
      Options.Staleness := Fail_If_Stale;
      if Base = "index" and then Target = "worktree" then
         Request := Index_To_Worktree;
      else
         if Target not in "worktree" | "index" then
            Git_Changes.Revisions.Resolve (Repo, Target, Tip, Error);
            Check;
         end if;
         if Base'Length >= 11
           and then Base (Base'First .. Base'First + 10) = "merge-base:"
         then
            Git_Changes.Revisions.Merge_Base
              (Repo,
               Base (Base'First + 11 .. Base'Last),
               (if Length (Tip) = 0 then "HEAD" else To_String (Tip)),
               Base_Id,
               Error);
            Check;
         elsif Base in "worktree" | "index" then
            raise Invalid with "unsupported comparison base";
         else
            Base_Id := To_Unbounded_String (Base);
         end if;
         Request :=
           (if Target = "worktree"
            then Tree_To_Worktree (To_String (Base_Id))
            elsif Target = "index"
            then Tree_To_Index (To_String (Base_Id))
            else Tree_To_Tree (To_String (Base_Id), To_String (Tip)));
      end if;
      Capture (Repo, Request, Options, Changes, Error);
      Check;
   end Compare;

   --  Private, NUL-delimited records. The frontend owns public JSON and
   --  terminal escaping. Neither filesystem names nor text fields contain NUL.
   procedure Field (Value : String) is
   begin
      Text_File_IO.Print (Value & ASCII.NUL);
   end Field;
   function Num (Value : Natural) return String
   is (Ada.Strings.Fixed.Trim (Value'Image, Ada.Strings.Both));

   procedure Location
     (State, Path, Version, Kind : String;
      First, Stop, Line          : Natural;
      Text                       : String) is
   begin
      Field ("location");
      Field (Root_Path (Repo));
      Field (Git_Directory (Repo));
      Field (State);
      Field (Path);
      Field (Version);
      Field (Kind);
      Field (Num (First));
      Field (Num (Stop));
      Field (Num (Line));
      Field (Text);
   end Location;

   procedure Search (Pattern, Base, Target, Scope : String; Limit : Positive)
   is
      Changes : Change_Set;
      Which   : constant Side :=
        (if Scope = "removed" then Old_Side else New_Side);
      Count   : Natural := 0;

      procedure Scan (Text, Path, State, Version : String; File : Natural) is
         Pos         : Offset := 0;
         Line        : Positive := 1;
         Span_Number : Positive := 1;
         procedure Scan_Line (Last : Offset) is
            Cursor : Offset := Pos;
            Hit    : Hit_Array (1 .. 32);
            Used   : Natural;
            Next   : Offset;
         begin
            while Cursor < Last loop
               Page (Text, Pattern, Cursor, Last, Hit, Used, Next);
               for I in 1 .. Used loop
                  if Count = Limit then
                     raise Limit_Reached;
                  end if;
                  Count := Count + 1;
                  declare
                     Start : constant Offset :=
                       Natural'Max (Pos, Hit (I) - 80);
                  begin
                     Location
                       (State,
                        Path,
                        Version,
                        "file",
                        Hit (I),
                        Hit (I) + Pattern'Length,
                        Line,
                        Text (Start + 1 .. Natural'Min (Last, Start + 240)));
                  end;
               end loop;
               Cursor := Next;
            end loop;
         end Scan_Line;
      begin
         if (for some C of Text => C = ASCII.NUL) then
            return;
         end if;
         while Pos < Text'Length loop
            declare
               Last     : constant Offset := Advance (Text, Pos, 1);
               Selected : Boolean := File = 0;
            begin
               if File /= 0 then
                  while Span_Number <= Span_Count (Changes, File) loop
                     declare
                        R     : constant Changed_Span :=
                          Span (Changes, File, Span_Number);
                        First : constant Natural :=
                          (if Which = Old_Side
                           then R.Old_First
                           else R.New_First);
                        N     : constant Natural :=
                          (if Which = Old_Side
                           then R.Old_Count
                           else R.New_Count);
                     begin
                        if N > 0
                          and then (Line < First or else Line - First < N)
                        then
                           Selected := Line >= First;
                           exit;
                        end if;
                     end;
                     Span_Number := Span_Number + 1;
                  end loop;
                  exit when Span_Number > Span_Count (Changes, File);
               end if;
               if Selected then
                  Scan_Line (Last - Boolean'Pos (Text (Last) = ASCII.LF));
               end if;
               Pos := Last;
               Line := Line + 1;
            end;
         end loop;
      end Scan;
   begin
      if Pattern'Length = 0
        or else (for some C of Pattern => C in ASCII.LF | ASCII.NUL)
      then
         raise Invalid with "expected a nonempty single-line literal";
      end if;
      if Scope = "all" then
         declare
            State      : constant S.Snapshot := Snapshot (Target);
            Candidates : S.Match_List;
            Previous   : Unbounded_String;
         begin
            S.Search
              (Repo, State, Pattern, Result => Candidates, Error => Error);
            Check;
            for I in 1 .. S.Count (Candidates) loop
               declare
                  Path             : constant String := S.Path (Candidates, I);
                  Content, Version : Unbounded_String;
                  Kind             : S.Entry_Kind;
               begin
                  if Previous /= Path then
                     S.Observe
                       (Repo, State, Path, Content, Version, Kind, Error);
                     Check;
                     if Kind = S.Regular_File then
                        Scan
                          (To_String (Content),
                           Path,
                           Endpoint (State),
                           To_String (Version),
                           0);
                     end if;
                     Previous := To_Unbounded_String (Path);
                  end if;
               end;
            end loop;
         end;
      else
         Compare (Base, Target, Changes);
         declare
            E     : constant Endpoint_Info :=
              (if Which = Old_Side
               then Old_Endpoint (Changes)
               else New_Endpoint (Changes));
            State : constant String :=
              (case Kind (E) is
                 when Tree_Endpoint     => Resolved_Identity (E),
                 when Index_Endpoint    => "index",
                 when Worktree_Endpoint => "worktree");
         begin
            for F in 1 .. File_Count (Changes) loop
               if File_Kind (Changes, F) = Unmerged then
                  raise Invalid with "unmerged file in comparison";
               end if;
               if Span_Count (Changes, F) > 0
                 and then not Is_Binary (Changes, F)
                 and then Has_Mode (Changes, F, Which)
                 and then Mode (Changes, F, Which) in "100644" | "100755"
               then
                  if not Content_Available (Changes, F, Which) then
                     raise Invalid with File_Diagnostic (Changes, F);
                  end if;
                  declare
                     Content : Unbounded_String;
                  begin
                     Git_Changes.Contents.Load
                       (Changes, F, Which, Content, Error);
                     Check;
                     declare
                        Text : constant String := To_String (Content);
                     begin
                        Scan
                          (Text,
                           Path (Changes, F, Which),
                           State,
                           GNAT.SHA256.Digest (Text),
                           F);
                     end;
                  end;
               end if;
            end loop;
         end;
      end if;
      Field ("complete");
   exception
      when Limit_Reached =>
         Field ("truncated");
   end Search;

   procedure Read_Location is
      State            : constant S.Snapshot := Snapshot (Argument (2));
      Path             : constant String := Argument (3);
      Content, Version : Unbounded_String;
      Kind             : S.Entry_Kind;
      By_Ref           : constant Boolean := Argument (4) /= "";
      First, Stop      : Offset;
      First_Line       : Positive;
      Context          : constant Natural := Natural'Value (Argument (9));
   begin
      if By_Ref
        and then (Argument (10) /= Root_Path (Repo)
                  or else Argument (11) /= Git_Directory (Repo))
      then
         raise Invalid
           with "reference belongs to a different repository or worktree";
      end if;
      S.Observe (Repo, State, Path, Content, Version, Kind, Error);
      if By_Ref and then not Git_Changes.Success (Error) then
         raise Stale with "cannot reopen observed path: " & Detail (Error);
      end if;
      Check;
      declare
         Text      : constant String := To_String (Content);
         Kind_Name : constant String :=
           (if Kind = S.Regular_File then "file" else "link");
         A         : constant Natural := Natural'Value (Argument (7));
         B         : constant Natural := Natural'Value (Argument (8));
      begin
         if By_Ref
           and then (Argument (4) /= To_String (Version)
                     or else Argument (5) /= Kind_Name)
         then
            raise Stale with "file version or kind changed; read it again";
         end if;
         if (for some C of Text => C = ASCII.NUL) then
            raise Invalid with "binary content";
         end if;
         if Argument (6) = "bytes" then
            if A > B or else B > Text'Length then
               raise Invalid with "byte range outside file";
            end if;
            First := A;
            Stop := B;
            First_Line := Line_At (Text, First);
         else
            if A = 0 or else B < A then
               raise Invalid with "invalid line range";
            end if;
            First := Advance (Text, 0, A - 1);
            if First = Text'Length and then A /= 1 then
               raise Invalid with "line beyond EOF";
            end if;
            Stop := Advance (Text, First, B - A + 1);
            First_Line := A;
         end if;
         if Argument (1) in "preview" | "apply" then
            if not By_Ref
              or else S.Kind (State) /= Worktree_Endpoint
              or else Kind /= S.Regular_File
            then
               raise Invalid
                 with "editing requires an observed worktree regular file";
            end if;
            Repo_Edit_IO.Edit
              (Root_Path (Repo),
               Path,
               Text,
               First,
               Stop,
               Argument (12),
               Apply => Argument (1) = "apply");
            return;
         end if;
         declare
            Start_Line : constant Positive :=
              Positive'Max (1, First_Line - Context);
            Start      : constant Offset := Advance (Text, 0, Start_Line - 1);
            Last_Line  : constant Positive :=
              Line_At (Text, (if Stop > First then Stop - 1 else First));
            Last       : constant Offset :=
              Advance
                (Text,
                 Start,
                 Natural'Min (Text'Length + 1, Last_Line - Start_Line + 1)
                 + Natural'Min (Context, Text'Length));
         begin
            Location
              (Endpoint (State),
               Path,
               To_String (Version),
               Kind_Name,
               First,
               Stop,
               Start_Line,
               Text (Start + 1 .. Last));
         end;
      end;
   end Read_Location;
begin
   Git_Changes.Repositories.Open (".", Repo, Error);
   Check;
   if Argument (1) = "changes" then
      declare
         Changes : Change_Set;
      begin
         Compare (Argument (2), Argument (3), Changes);
         Git_Changes.JSON.Write (Repo, Changes);
      end;
   elsif Argument (1) = "search" then
      Search
        (Argument (2),
         Argument (3),
         Argument (4),
         Argument (5),
         Positive'Value (Argument (6)));
   elsif Argument (1) in "show" | "apply" | "preview" then
      Read_Location;
   else
      raise Invalid with "unknown operation";
   end if;
exception
   when E : Stale | Patch_Trees.Stale =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "stale: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (3);
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (2);
end Repo_Worker;
