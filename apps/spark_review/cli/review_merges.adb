with Ada.Strings.Fixed;
with Ada.Strings;
with Diff_Text;
with Git_Changes.Contents;
with Git_Changes.History;
with Git_Changes.Revisions;
with Line_Alignments;

package body Review_Merges
  with SPARK_Mode => Off
is
   use Ada.Strings.Unbounded;
   use Git_Changes;
   use Merge_Analysis;

   procedure Check (Error : Error_Info) is
   begin
      if not Success (Error) then
         raise Constraint_Error
           with Git_Changes.Operation (Error) & ": " & Detail (Error);
      end if;
   end Check;

   function Count (Data : Inputs) return Natural
   is (Natural (Data.Pending.Length));
   function Next_Path (Data : Inputs) return String
   is (Data.Pending.First_Key);

   function Candidate (Set : Change_Set; F : Positive) return Boolean
   is (File_Kind (Set, F) = Modified
       and then not Is_Binary (Set, F)
       and then (for all S in Side => Mode (Set, F, S) in "100644" | "100755")
       and then Object_Id (Set, F, Old_Side) /= Object_Id (Set, F, New_Side));

   procedure Prepare
     (Data    : out Inputs;
      Repo    : Repository;
      Changes : Change_Set;
      Paths   : Pathspec_Array;
      Options : Capture_Options)
   is
      package Indices is new
        Ada.Containers.Indefinite_Ordered_Maps (String, Positive);
      Left_Files : Indices.Map;
      Log        : History.Log;
      Error      : Error_Info;
      Base       : Unbounded_String;
      Parent     : constant String := Requested_Name (Old_Endpoint (Changes));
      Commit     : constant String := Requested_Name (New_Endpoint (Changes));
      Opt        : Capture_Options := Options;
   begin
      History.Load
        (Repo,
         (Start => To_Unbounded_String (Commit), Max_Count => 1, others => <>),
         Opt,
         Log,
         Error);
      Check (Error);
      if History.Count (Log) /= 1 or else History.Commit_Id (Log, 1) /= Commit
      then
         raise Constraint_Error with "cannot read merge parents";
      end if;
      declare
         Parents : constant String := History.Parents (Log, 1);
         Sep     : constant Natural := Ada.Strings.Fixed.Index (Parents, " ");
      begin
         if Sep = 0
           or else Ada.Strings.Fixed.Index
                     (Parents (Sep + 1 .. Parents'Last), " ")
                   /= 0
         then
            raise Constraint_Error with "--merge requires a two-parent commit";
         end if;
         declare
            Other : Unbounded_String;
         begin
            --  The history view abbreviates parent IDs for display.
            --  Use it for arity only. Resolve from the pinned commit.
            Revisions.Resolve_Commit (Repo, Commit & "^2", Other, Error);
            Check (Error);
            Revisions.Merge_Base
              (Repo, Parent, To_String (Other), Base, Error);
            Check (Error);
            Opt.Detect_Renames := False;
            Capture
              (Repo,
               Tree_To_Tree (To_String (Base), Parent),
               Paths,
               Opt,
               Data.Left,
               Error);
            Check (Error);
            Capture
              (Repo,
               Tree_To_Tree (To_String (Base), To_String (Other)),
               Paths,
               Opt,
               Data.Right,
               Error);
            Check (Error);
         end;
      end;
      for F in 1 .. File_Count (Data.Left) loop
         if Candidate (Data.Left, F) then
            Left_Files.Insert (Path (Data.Left, F, New_Side), F);
         end if;
      end loop;
      for R in 1 .. File_Count (Data.Right) loop
         if Candidate (Data.Right, R) then
            declare
               Name : constant String := Path (Data.Right, R, New_Side);
               I    : constant Indices.Cursor := Left_Files.Find (Name);
            begin
               if Indices.Has_Element (I)
                 and then Object_Id (Data.Left, Indices.Element (I), New_Side)
                          /= Object_Id (Data.Right, R, New_Side)
               then
                  Data.Pending.Insert (Name, (Indices.Element (I), R));
               end if;
            end;
         end if;
      end loop;
   end Prepare;

   procedure Take
     (Data     : in out Inputs;
      Name     : String;
      Limit    : Positive;
      State    : File_State;
      Parent   : Unbounded_String;
      Recorded : Unbounded_String;
      Note     : out Unbounded_String;
      Examples : out Review_Result)
   is
      C                 : Pairs.Cursor := Data.Pending.Find (Name);
      Base, Left, Right : Unbounded_String;
      Error             : Error_Info;
      procedure Read
        (Set : Change_Set; F : Positive; S : Side; Text : out Unbounded_String)
      is
      begin
         Contents.Load (Set, F, S, Text, Error);
         if Code (Error) = Resource_Limit then
            raise Diff_Text.Limit_Error;
         end if;
         Check (Error);
         if Length (Text) > Line_Alignments.Max_Bytes then
            raise Diff_Text.Limit_Error;
         end if;
      end Read;
   begin
      Note := Null_Unbounded_String;
      Examples := (others => <>);
      if not Pairs.Has_Element (C) then
         return;
      end if;
      declare
         P : constant Pair := Pairs.Element (C);
      begin
         Data.Pending.Delete (C);
         if State = Excluded then
            return;
         end if;
         Read (Data.Left, P.L, Old_Side, Base);
         if State = Changed then
            --  The ordinary diff already loaded this exact object.
            if Length (Parent) > Line_Alignments.Max_Bytes then
               raise Diff_Text.Limit_Error;
            end if;
            Left := Parent;
         else
            Read (Data.Left, P.L, New_Side, Left);
         end if;
         Read (Data.Right, P.R, New_Side, Right);
      end;
      if Index (Base, [1 => ASCII.NUL]) /= 0
        or else Index (Left, [1 => ASCII.NUL]) /= 0
        or else Index (Right, [1 => ASCII.NUL]) /= 0
        or else Index (Recorded, [1 => ASCII.NUL]) /= 0
      then
         return;
      end if;
      Inspect
        (To_String (Base),
         To_String (Left),
         To_String (Right),
         To_String (if State = Changed then Recorded else Left),
         Examples,
         Limit);
      case Examples.Kind is
         when Mixed | Ambiguous =>
            Note :=
              To_Unbounded_String
                (Ada.Strings.Fixed.Trim
                   (Examples.Ambiguities'Image, Ada.Strings.Left)
                 & (if Examples.Ambiguities = 1
                    then " region"
                    else " regions"));
            if Examples.Kind = Mixed then
               Append (Note, "  conflict also possible");
            end if;

         when Conditional       =>
            Note :=
              To_Unbounded_String
                ("MERGE  one clean result, conflict also possible");

         when Inevitable        =>
            Note :=
              To_Unbounded_String
                ("MERGE  inevitable conflict under line policy");
            return;

         when Unique            =>
            if State = Changed and then Examples.Recorded = First_Example then
               return;
            end if;
            Note := To_Unbounded_String ("MERGE  unique clean result");
      end case;
      Append
        (Note,
         (case Examples.Recorded is
            when First_Example | Second_Example => "  recorded is clean",
            when Another_Clean                  =>
              "  recorded is another clean result",
            when Markers                        =>
              "  recorded matches conflict markers",
            when Impossible                     =>
              "  recorded outside line policy",
            when Unknown                        =>
              "  recorded match unresolved"));
   exception
      when Diff_Text.Limit_Error =>
         Note := To_Unbounded_String ("MERGE  unresolved (analysis limit)");
         Examples := (others => <>);
   end Take;
end Review_Merges;
