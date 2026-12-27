with Command_Choices;       use Command_Choices;
with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Containers.Indefinite_Vectors;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Interfaces.C;
with Git_Changes;
with Git_Changes.Repositories;
with Git_Changes.Revisions;
with Merge_Analysis;
with Review_Documents;
with Review_Repository;
with Review_Display;
with Review_Style;
with Text_Diffs;
with Text_File_IO;

procedure Spark_Review_Main with SPARK_Mode => Off is
   use type Interfaces.C.int;
   use type Ada.Containers.Count_Type;
   package Strings is new Ada.Containers.Indefinite_Vectors (Positive, String);
   Operands, Paths          : Strings.Vector;
   Root                     : Unbounded_String := To_Unbounded_String (".");
   Pager_Mode, Color_Mode   : Choice := Auto;
   Scheme                   : Review_Style.Theme := Review_Style.Light;
   Context                  : Natural := 3;
   Method                   : Text_Diffs.Algorithm := Text_Diffs.Histogram;
   type Comparison_Mode is (Default, Staged, Commit, Merge, No_Index);
   Mode                     : Comparison_Mode := Default;
   Merge_Limit              : Natural := 0;
   After_Options, Exit_Code : Boolean := False;
   I                        : Positive := 1;
   D                        : Review_Documents.Document;
   function Isatty (FD : Interfaces.C.int) return Interfaces.C.int
   with Import, Convention => C, External_Name => "isatty";
   function TTY return Boolean
   is (Isatty (0) /= 0 and then Isatty (1) /= 0);
   function Dumb return Boolean
   is (Ada.Environment_Variables.Exists ("TERM")
       and then Ada.Environment_Variables.Value ("TERM") = "dumb");
   function Parse_Choice (Value : String) return Choice is
   begin
      if not Valid (Value) then
         raise Constraint_Error with "expected auto, always or never";
      end if;
      return Command_Choices.Value (Value);
   end Parse_Choice;
   function Number (Value : String) return Natural is
      N : Natural;
   begin
      if Value'Length = 0 or else not (for all C of Value => C in '0' .. '9')
      then
         raise Constraint_Error with "invalid context count";
      end if;
      N := Natural'Value (Value);
      if N > 10_000 then
         raise Constraint_Error with "context must be 0..10000";
      end if;
      return N;
   end Number;
   function Next return String is
   begin
      if I = Argument_Count then
         raise Constraint_Error with "missing option value";
      end if;
      I := I + 1;
      return Argument (I);
   end Next;
   procedure Select_Mode (Selected : Comparison_Mode) is
   begin
      if Mode /= Default and then Mode /= Selected then
         raise Constraint_Error
           with
             "choose only one of --staged, --commit, --merge and --no-index";
      end if;
      Mode := Selected;
   end Select_Mode;
   procedure Help is
      use Ada.Text_IO;
   begin
      Put_Line ("Usage: spark-review [OPTIONS] [OLD [NEW]] [-- PATH...]");
      Put_Line ("       spark-review [OPTIONS] --commit [REV] [-- PATH...]");
      Put_Line ("       spark-review [OPTIONS] --merge [REV] [-- PATH...]");
      Put_Line ("       spark-review [OPTIONS] --no-index OLD_FILE NEW_FILE");
      Put_Line ("Read Git changes with syntax colours.");
      Put_Line
        ("No revisions: index vs tracked worktree. One: revision vs worktree.");
      Put_Line
        ("Two: revision vs revision. --staged [REV]: revision (HEAD) vs index.");
      Put_Line
        ("  --commit [REV]         show message and changes for REV (default HEAD)");
      Put_Line
        ("                         against its first parent or the empty tree");
      Put_Line
        ("  --merge [REV]          review a two-parent commit and clean alternatives");
      Put_Line
        ("  --merge-limit N        search budget per file (default"
         & Merge_Analysis.Default_Limit'Image
         & ")");
      Put_Line
        ("  --repo DIR             repository (default current directory)");
      Put_Line
        ("  --diff=patience|histogram|myers  diff algorithm (default histogram)");
      Put_Line
        ("  -U N, -UN, --context N context lines (default 3, maximum 10000)");
      Put_Line
        ("  --color=auto|always|never  auto respects NO_COLOR and TERM=dumb");
      Put_Line ("  --pager=auto|always|never  auto pages on a terminal");
      Put_Line ("  --no-pager             print the document to stdout");
      Put_Line
        ("  --theme=dark|light     coordinated palette (default light)");
      Put_Line
        ("  --exit-code            return 1 for differences (otherwise 0)");
      Put_Line
        ("Pager: q quit; arrows or hjkl; space/b page; d/u half page; g/G ends;");
      Put_Line
        ("       / literal search, n/N repeat; [/] previous/next hunk, {/} file.");
      Put_Line ("       a/A next/previous clean alternative comparison.");
      Put_Line
        ("Ada/SPARK, Python and OCaml use independent full-file lexer state.");
      Put_Line
        ("Source controls are shown as \xNN; this is a viewer, not patch output.");
      Put_Line
        ("Limits: 8 MiB per input file, 64 MiB display document. Exit 2: trouble.");
   end Help;
begin
   while I <= Argument_Count loop
      declare
         Arg : constant String := Argument (I);
      begin
         if After_Options then
            if Mode = No_Index then
               Operands.Append (Arg);
            else
               Paths.Append (Arg);
            end if;
         elsif Arg = "--help" or else Arg = "-h" then
            Help;
            return;
         elsif Arg = "--" then
            After_Options := True;
         elsif Arg = "--repo" then
            Root := To_Unbounded_String (Next);
         elsif Arg = "--staged" or else Arg = "--cached" then
            Select_Mode (Staged);
         elsif Arg = "--commit" then
            Select_Mode (Commit);
         elsif Arg = "--merge" then
            Select_Mode (Merge);
         elsif Arg = "--merge-limit" then
            declare
               Value : constant String := Next;
            begin
               if Value'Length = 0
                 or else (for some C of Value => C not in '0' .. '9')
               then
                  raise Constraint_Error;
               end if;
               Merge_Limit := Positive (Integer'Value (Value));
            exception
               when Constraint_Error =>
                  raise Constraint_Error
                    with "--merge-limit requires a positive integer";
            end;
         elsif Arg = "--no-index" then
            Select_Mode (No_Index);
         elsif Arg = "--no-pager" then
            Pager_Mode := Never;
         elsif Arg = "--exit-code" then
            Exit_Code := True;
         elsif Arg = "--diff=patience" then
            Method := Text_Diffs.Patience;
         elsif Arg = "--diff=histogram" then
            Method := Text_Diffs.Histogram;
         elsif Arg = "--diff=myers" then
            Method := Text_Diffs.Myers;
         elsif Arg = "-U" or else Arg = "--context" then
            Context := Number (Next);
         elsif Arg'Length > 2 and then Arg (Arg'First .. Arg'First + 1) = "-U"
         then
            Context := Number (Arg (Arg'First + 2 .. Arg'Last));
         elsif Arg'Length > 8
           and then Arg (Arg'First .. Arg'First + 7) = "--color="
         then
            Color_Mode := Parse_Choice (Arg (Arg'First + 8 .. Arg'Last));
         elsif Arg'Length > 8
           and then Arg (Arg'First .. Arg'First + 7) = "--pager="
         then
            Pager_Mode := Parse_Choice (Arg (Arg'First + 8 .. Arg'Last));
         elsif Arg = "--theme=dark" then
            Scheme := Review_Style.Dark;
         elsif Arg = "--theme=light" then
            Scheme := Review_Style.Light;
         elsif Arg'Length > 0 and then Arg (Arg'First) = '-' then
            raise Constraint_Error with "unknown option: " & Arg;
         else
            Operands.Append (Arg);
         end if;
      end;
      I := I + 1;
   end loop;
   if Merge_Limit /= 0 and then Mode /= Merge then
      raise Constraint_Error with "--merge-limit requires --merge";
   end if;
   if Pager_Mode = Always and then not TTY then
      raise Constraint_Error with "the pager requires a terminal";
   end if;
   if Mode = No_Index then
      if Operands.Length /= 2 or else not Paths.Is_Empty then
         raise Constraint_Error
           with "--no-index requires exactly two file operands";
      end if;
      declare
         Work     : Review_Documents.Builder;
         Old      : constant String :=
           Text_File_IO.Load
             (Operands (1), 8 * 1024 * 1024, Allow_Nul => True);
         New_Text : constant String :=
           Text_File_IO.Load
             (Operands (2), 8 * 1024 * 1024, Allow_Nul => True);
      begin
         Review_Documents.Start (Work, 1);
         Review_Documents.Add_File
           (Work, Old, New_Text, Operands (1), Operands (2), Context, Method);
         Review_Documents.Finish (Work, D);
      end;
   else
      if Operands.Length > 2
        or else (Mode in Staged | Commit | Merge and then Operands.Length > 1)
      then
         raise Constraint_Error
           with
             "expected at most two revisions (one with --staged, --commit or --merge)";
      end if;
      declare
         use Git_Changes;
         Repo       : Git_Changes.Repository;
         Error      : Error_Info;
         Comparison : Git_Changes.Comparison;
         Specs      : Pathspec_Array (1 .. Natural (Paths.Length));
      begin
         for P in Specs'Range loop
            Specs (P) := To_Unbounded_String (Paths (P));
         end loop;
         Git_Changes.Repositories.Open (To_String (Root), Repo, Error);
         if not Git_Changes.Success (Error) then
            raise Constraint_Error
              with Operation (Error) & ": " & Detail (Error);
         end if;
         if Mode in Commit | Merge then
            Comparison :=
              Review_Repository.Commit_Change
                (Repo, (if Operands.Is_Empty then "HEAD" else Operands (1)));
         elsif Mode = Staged then
            if Operands.Is_Empty then
               declare
                  Revision : Unbounded_String;
               begin
                  Git_Changes.Revisions.Resolve
                    (Repo, "HEAD", Revision, Error);
                  if Code (Error) = Unresolved_Revision then
                     Git_Changes.Revisions.Empty_Tree (Repo, Revision, Error);
                  end if;
                  if not Git_Changes.Success (Error) then
                     raise Constraint_Error with Detail (Error);
                  end if;
                  Comparison := Tree_To_Index (To_String (Revision));
               end;
            else
               Comparison := Tree_To_Index (Operands (1));
            end if;
         elsif Operands.Is_Empty then
            Comparison := Index_To_Worktree;
         elsif Operands.Length = 1 then
            Comparison := Tree_To_Worktree (Operands (1));
         else
            Comparison := Tree_To_Tree (Operands (1), Operands (2));
         end if;
         Review_Repository.Load
           (Repo,
            Comparison,
            Specs,
            Context,
            Method,
            D,
            Show_Message => Mode in Commit | Merge,
            Merge_Limit  =>
              (if Mode /= Merge
               then 0
               elsif Merge_Limit = 0
               then Merge_Analysis.Default_Limit
               else Merge_Limit));
      end;
   end if;
   Review_Display.Show
     (D,
      Scheme,
      Pager =>
        Resolve (Pager_Mode, Pager_Mode = Auto and then TTY and then not Dumb),
      Color =>
        Resolve
          (Color_Mode,
           Color_Mode = Auto
           and then Isatty (1) /= 0
           and then not Dumb
           and then not Ada.Environment_Variables.Exists ("NO_COLOR")));
   if Exit_Code and then (for some Row of D.Rows.all => Row.File_Start) then
      Set_Exit_Status (1);
   end if;
exception
   when Storage_Error =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "spark-review: resource limit exceeded");
      Set_Exit_Status (2);
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "spark-review: "
         & Review_Documents.Safe (Ada.Exceptions.Exception_Message (E)));
      Set_Exit_Status (2);
end Spark_Review_Main;
