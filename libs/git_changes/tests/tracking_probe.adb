with Ada.Command_Line;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with Git_Changes;
with Git_Changes.Blame;
with Git_Changes.History;
with Git_Changes.Repositories;
with Git_Changes.Snapshots;

--  Following a line through history: where each line of PATH at HEAD^ is at
--  HEAD, who last changed each line at HEAD and in the working tree, and
--  which commits changed lines FIRST .. LAST of PATH at HEAD.

procedure Tracking_Probe is
   use Ada.Command_Line;
   use Ada.Strings.Unbounded;
   use Ada.Text_IO;
   use Git_Changes;

   Repo    : Repository;
   Changes : Change_Set;
   Error   : Error_Info;

   procedure Fail (Where : String) is
   begin
      Put_Line
        (Standard_Error,
         Where
         & ": "
         & Error_Code'Image (Code (Error))
         & ": "
         & Detail (Error));
      Set_Exit_Status (Failure);
   end Fail;

   procedure Show_Blame (Label : String; Shot : Snapshots.Snapshot) is
      Notes : Git_Changes.Blame.Annotation;
   begin
      Git_Changes.Blame.Load
        (Repo, Shot, Argument (2), Result => Notes, Error => Error);
      if not Git_Changes.Success (Error) then
         Put_Line (Label & "-error=" & Error_Code'Image (Code (Error)));
         return;
      end if;
      for L in 1 .. Git_Changes.Blame.Count (Notes) loop
         Put_Line
           (Label
            & L'Image
            & " "
            & Git_Changes.Blame.Commit_Id (Notes, L)
            & (if Git_Changes.Blame.Is_Uncommitted (Notes, L)
               then " uncommitted"
               else "")
            & " from"
            & Git_Changes.Blame.Original_Line (Notes, L)'Image
            & " "
            & Git_Changes.Blame.Original_Path (Notes, L)
            & " by "
            & Git_Changes.Blame.Author (Notes, L)
            & " on "
            & Git_Changes.Blame.Author_Date (Notes, L)
            & ": "
            & Git_Changes.Blame.Summary (Notes, L));
      end loop;
   end Show_Blame;
begin
   if Argument_Count /= 4 then
      Put_Line
        (Standard_Error, "usage: tracking_probe REPOSITORY PATH FIRST LAST");
      Set_Exit_Status (Failure);
      return;
   end if;
   Git_Changes.Repositories.Open (Argument (1), Repo, Error);
   if not Git_Changes.Success (Error) then
      Fail ("open");
      return;
   end if;

   Capture
     (Repo,
      Tree_To_Tree ("HEAD^", "HEAD"),
      Changes => Changes,
      Error   => Error);
   if not Git_Changes.Success (Error) then
      Fail ("capture");
      return;
   end if;
   for L in 1 .. 12 loop
      declare
         Forward : constant Line_Mapping :=
           Map_Path_Line (Changes, Argument (2), L, Old_Side);
         Back    : constant Line_Mapping :=
           Map_Path_Line (Changes, Argument (2), L, New_Side);
      begin
         Put_Line
           ("map"
            & L'Image
            & " ->"
            & Forward.Line'Image
            & (if Forward.Exact then " exact" else " near")
            & " <-"
            & Back.Line'Image
            & (if Back.Exact then " exact" else " near"));
      end;
   end loop;
   Put_Line
     ("unnamed"
      & Map_Path_Line (Changes, "no-such-file", 5, Old_Side).Line'Image);

   Show_Blame ("blame", Snapshots.Tree ("HEAD"));
   Show_Blame ("worktree", Snapshots.Worktree);
   Show_Blame ("index", Snapshots.Index);
   Show_Blame ("option", Snapshots.Tree ("--all"));

   declare
      Filter : History.Filter;
      Log    : History.Log;
   begin
      Filter.Range_Path := To_Unbounded_String (Argument (2));
      Filter.Range_First := Positive'Value (Argument (3));
      Filter.Range_Last := Positive'Value (Argument (4));
      History.Load (Repo, Filter, Result => Log, Error => Error);
      if not Git_Changes.Success (Error) then
         Fail ("range history");
         return;
      end if;
      Put ("range=");
      for N in 1 .. History.Count (Log) loop
         Put (History.Subject (Log, N) & ";");
      end loop;
      New_Line;

      Filter := History.No_Filter;
      Filter.Max_Count := 1;
      History.Load (Repo, Filter, Result => Log, Error => Error);
      if not Git_Changes.Success (Error) then
         Fail ("limited history");
         return;
      end if;
      Put_Line ("limited=" & History.Count (Log)'Image);
   end;
end Tracking_Probe;
