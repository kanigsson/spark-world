with Review_Assembly;
with Merge_Analysis;
with Review_Merges;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Git_Changes.History;
with Git_Changes.Revisions;
with Git_Changes.Contents;

package body Review_Repository
  with SPARK_Mode => Off
is
   use Git_Changes;
   procedure Check (Error : Error_Info) is
   begin
      if not Success (Error) then
         raise Constraint_Error with Operation (Error) & ": " & Detail (Error);
      end if;
   end Check;

   function Commit_Change
     (Repo : Git_Changes.Repository; Revision : String) return Comparison
   is
      Commit, Base : Unbounded_String;
      Has_Parent   : Boolean;
      Error        : Error_Info;
   begin
      Git_Changes.Revisions.Resolve_Commit (Repo, Revision, Commit, Error);
      Check (Error);
      Git_Changes.Revisions.First_Parent
        (Repo, To_String (Commit), Base, Has_Parent, Error);
      Check (Error);
      if not Has_Parent then
         Git_Changes.Revisions.Empty_Tree (Repo, Base, Error);
         Check (Error);
      end if;
      return Tree_To_Tree (To_String (Base), To_String (Commit));
   end Commit_Change;

   procedure Load
     (Repo         : Git_Changes.Repository;
      Comparison   : Git_Changes.Comparison;
      Paths        : Git_Changes.Pathspec_Array;
      Context      : Natural;
      Method       : Text_Diffs.Algorithm;
      D            : in out Review_Documents.Document;
      Show_Message : Boolean;
      Merge_Limit  : Natural)
   is
      Work     : Review_Documents.Builder;
      Message  : Unbounded_String;
      Changes  : Change_Set;
      Error    : Error_Info;
      Options  : Capture_Options := Default_Options;
      Inputs   : Review_Merges.Inputs;
      Note     : Unbounded_String;
      Examples : Merge_Analysis.Review_Result;

      procedure Alternatives (Name : String) is
         use Merge_Analysis;
         Matches       : constant Boolean :=
           Examples.Recorded in First_Example | Second_Example;
         Reverse_Order : constant Boolean :=
           Examples.Recorded = Second_Example;
      begin
         if Examples.Ambiguities > 0 then
            Review_Documents.Add_File
              (Work,
               To_String
                 (if Reverse_Order then Examples.Second else Examples.First),
               To_String
                 (if Reverse_Order then Examples.First else Examples.Second),
               Name,
               Name,
               Context,
               Method,
               Extra => To_String (Note),
               View  =>
                 (if Matches
                  then Review_Assembly.Recorded_Alternative
                  else Review_Assembly.Clean_Examples));
         end if;
      end Alternatives;
   begin
      Options.Max_Content_Bytes := 8 * 1024 * 1024;
      Options.Staleness := Fail_If_Stale;
      Capture (Repo, Comparison, Paths, Options, Changes, Error);
      Check (Error);
      if Merge_Limit > 0 then
         Review_Merges.Prepare (Inputs, Repo, Changes, Paths, Options);
      end if;
      if Show_Message
        and then (Paths'Length = 0
                  or else File_Count (Changes) > 0
                  or else Review_Merges.Count (Inputs) > 0)
      then
         declare
            Author, Date : Unbounded_String;
         begin
            --  Commit_Change supplied the pinned commit ID. The endpoint's
            --  resolved identity is the tree, which has no message.
            Git_Changes.History.Describe
              (Repo,
               Requested_Name (New_Endpoint (Changes)),
               Options,
               Author,
               Date,
               Message,
               Error);
            Check (Error);
         end;
      end if;
      Review_Documents.Start
        (Work,
         File_Count (Changes) + Review_Merges.Count (Inputs),
         To_String (Message));
      for F in 1 .. File_Count (Changes) loop
         declare
            Old, New_Text, Old_Path, New_Path, Extra : Unbounded_String;
            Diagnostic                               : constant Boolean :=
              Is_Submodule (Changes, F)
              or else File_Kind (Changes, F) = Unmerged;
         begin
            Old_Path :=
              To_Unbounded_String
                ((if Has_Path (Changes, F, Old_Side)
                  then Path (Changes, F, Old_Side)
                  else "/dev/null"));
            New_Path :=
              To_Unbounded_String
                ((if Has_Path (Changes, F, New_Side)
                  then Path (Changes, F, New_Side)
                  else "/dev/null"));
            Extra :=
              To_Unbounded_String (Change_Kind'Image (File_Kind (Changes, F)));
            if Has_Mode (Changes, F, Old_Side) then
               Append (Extra, "  old mode " & Mode (Changes, F, Old_Side));
            end if;
            if Has_Mode (Changes, F, New_Side) then
               Append (Extra, "  new mode " & Mode (Changes, F, New_Side));
            end if;
            if Diagnostic then
               Append (Extra, "  " & File_Diagnostic (Changes, F));
            elsif not Is_Binary (Changes, F) then
               if Has_Path (Changes, F, Old_Side) then
                  if not Content_Available (Changes, F, Old_Side) then
                     raise Constraint_Error with File_Diagnostic (Changes, F);
                  end if;
                  Git_Changes.Contents.Load (Changes, F, Old_Side, Old, Error);
                  Check (Error);
               end if;
               if Has_Path (Changes, F, New_Side) then
                  if not Content_Available (Changes, F, New_Side) then
                     raise Constraint_Error with File_Diagnostic (Changes, F);
                  end if;
                  Git_Changes.Contents.Load
                    (Changes, F, New_Side, New_Text, Error);
                  Check (Error);
               end if;
            end if;
            if Merge_Limit > 0 then
               Review_Merges.Take
                 (Inputs,
                  To_String (Old_Path),
                  Merge_Limit,
                  State    =>
                    (if File_Kind (Changes, F) = Modified
                       and then not Is_Binary (Changes, F)
                       and then Mode (Changes, F, New_Side)
                                in "100644" | "100755"
                     then Review_Merges.Changed
                     else Review_Merges.Excluded),
                  Parent   => Old,
                  Recorded => New_Text,
                  Note     => Note,
                  Examples => Examples);
               if Examples.Ambiguities > 0 then
                  Append (Extra, "  clean alternatives below");
               elsif Length (Note) > 0 then
                  Append (Extra, "  " & Note);
               end if;
            end if;
            Review_Documents.Add_File
              (Work,
               To_String (Old),
               To_String (New_Text),
               To_String (Old_Path),
               To_String (New_Path),
               Context,
               Method,
               Force_Header => True,
               Binary       => Is_Binary (Changes, F),
               Diagnostic   => Diagnostic,
               Extra        => To_String (Extra));
            Alternatives (To_String (New_Path));
         end;
      end loop;
      --  A merge may have kept the first parent's file verbatim. Its
      --  ambiguity is just as relevant even though no ordinary hunk exists.
      while Review_Merges.Count (Inputs) /= 0 loop
         declare
            Name : constant String := Review_Merges.Next_Path (Inputs);
         begin
            Review_Merges.Take
              (Inputs,
               Name,
               Merge_Limit,
               Review_Merges.Unchanged,
               Parent   => Null_Unbounded_String,
               Recorded => Null_Unbounded_String,
               Note     => Note,
               Examples => Examples);
            if Examples.Ambiguities > 0 then
               Append (Note, "  unchanged from first parent");
               Alternatives (Name);
            elsif Length (Note) > 0 then
               Review_Documents.Add_File
                 (Work,
                  "",
                  "",
                  Name,
                  Name,
                  Context,
                  Method,
                  Diagnostic => True,
                  Extra      =>
                    To_String (Note) & "  unchanged from first parent");
            end if;
         end;
      end loop;
      Review_Documents.Finish (Work, D);
   end Load;
end Review_Repository;
