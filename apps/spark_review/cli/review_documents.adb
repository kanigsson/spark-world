with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Review_Text;
with Source_Syntax;
with Text_Lines;
with Spark_Diffs;
with Diff_Hunks;
with Review_Style;
with Review_Assembly.Diffs;
with Tui.Text;

package body Review_Documents
  with SPARK_Mode => Off
is
   use Source_Syntax.Lexing;
   use Spark_Diffs;
   use Review_Assembly;
   use type Review_Style.Polarity;
   type Ends_Ref is access Text_Lines.Boundaries;
   procedure Free_Ends is new
     Ada.Unchecked_Deallocation (Text_Lines.Boundaries, Ends_Ref);
   procedure Free_Rows is new
     Ada.Unchecked_Deallocation (Review_Assembly.Rows, Rows_Ref);
   procedure Free_Files is new Ada.Unchecked_Deallocation (Changes, Files_Ref);
   procedure Free_Tokens is new
     Ada.Unchecked_Deallocation (Tokens, Tokens_Ref);

   function Safe (Text : String) return String is
   begin
      if Text'Length > Review_Text.Max_Input then
         raise Constraint_Error with "display text exceeds input limit";
      end if;
      return Review_Assembly.Safe (Text);
   end Safe;

   procedure Account
     (Work : in out Builder; Item : Row; Styles : Tokens_Ref := null) is
   begin
      if Work.Bytes > Max_Bytes - Length (Item.Text) - 1
        or else Natural (Work.Styles.Length) = Tui.Text.Max_Lines
      then
         raise Constraint_Error with "diff document exceeds display limit";
      end if;
      Work.Bytes := Work.Bytes + Length (Item.Text) + 1;
      Work.Styles.Append (Styles);
   end Account;

   procedure Start
     (Work : out Builder; Count : Natural; Message : String := "")
   is
      Prefix_Length : Natural;
   begin
      if Message'Length > Review_Text.Max_Input then
         raise Constraint_Error with "display text exceeds input limit";
      end if;
      Work.Files := new Changes (1 .. Count);
      Work.Message := To_Unbounded_String (Message);
      Work.Lines :=
        Text_Lines.Line_Count
          (Message (Message'First .. Message_End (Message)));
      Prefix_Length := (if Work.Lines = 0 then 0 else Work.Lines + 1);
      if Prefix_Length > Tui.Text.Max_Lines then
         raise Constraint_Error with "diff document exceeds display limit";
      end if;
      --  Message rows have no lexer colours. Reserve their slots before
      --  collecting the per-file token spans.
      Work.Styles.Set_Length (Ada.Containers.Count_Type (Prefix_Length));
   end Start;

   procedure Finish (Work : in out Builder; D : out Document) is
      --  Start reserves an upper bound. Only some files have a second
      --  comparison, so pass just the populated prefix to the assembler.
      Files   : Changes renames Work.Files (1 .. Work.Used);
      Written : Natural;
      Ends    : Ends_Ref := new Text_Lines.Boundaries (0 .. Work.Lines);
      Prefix  : Rows_Ref :=
        new Review_Assembly.Rows
              (1 .. (if Work.Lines = 0 then 0 else Work.Lines + 1));
   begin
      D.Rows :=
        new Review_Assembly.Rows (1 .. Prefix'Length + Natural (Size (Files)));
      Assemble
        (To_String (Work.Message),
         Files,
         Ends.all,
         Prefix.all,
         D.Rows.all,
         D.Bytes,
         Written);
      Free_Rows (Prefix);
      Free_Ends (Ends);
      for F of Files loop
         Free_Rows (F.Items);
      end loop;
      Free_Files (Work.Files);
      D.Styles.Move (Work.Styles);
      for Item of D.Rows.all loop
         if (for some C of To_String (Item.Text) =>
               C = ASCII.LF or else C = ASCII.ESC)
         then
            raise Program_Error with "unescaped display row";
         end if;
      end loop;
      if Written /= D.Rows'Length then
         raise Constraint_Error with "diff document exceeds display limit";
      end if;
   end Finish;

   procedure Add_File
     (Work                              : in out Builder;
      Old, New_Text, Old_Name, New_Name : String;
      Context                           : Natural;
      Method                            : Text_Diffs.Algorithm;
      Force_Header                      : Boolean := False;
      Binary                            : Boolean := False;
      Diagnostic                        : Boolean := False;
      Extra                             : String := "";
      View                              : Review_Assembly.Comparison_View :=
        Review_Assembly.Ordinary)
   is

      type Sequence_Ref is access Sequence;
      type Script_Ref is access Script;
      type Mask_Ref is access Diff_Hunks.Mask;
      type Hunks_Ref is access Diff_Hunks.Hunks;
      type Buffer_Ref is access Tui.Text.Buffer;

      procedure Free_Sequence is new
        Ada.Unchecked_Deallocation (Sequence, Sequence_Ref);
      procedure Free_Script is new
        Ada.Unchecked_Deallocation (Script, Script_Ref);
      procedure Free_Mask is new
        Ada.Unchecked_Deallocation (Diff_Hunks.Mask, Mask_Ref);
      procedure Free_Hunks is new
        Ada.Unchecked_Deallocation (Diff_Hunks.Hunks, Hunks_Ref);
      procedure Free_Buffer is new
        Ada.Unchecked_Deallocation (Tui.Text.Buffer, Buffer_Ref);
      A, B                    : Ends_Ref;
      Names, Old_IDs, New_IDs : Sequence_Ref;
      S                       : Script_Ref;
      Visible                 : Mask_Ref;
      H                       : Hunks_Ref;
      Old_Styles, New_Styles  : Tokens_Ref;
      Old_Buffer, New_Buffer  : Buffer_Ref;
      Last, H_Last            : Natural;

      File : Block renames Work.Files (Work.Used + 1);
      Info : constant File_Info :=
        (Classify (Old, New_Text, Force_Header, Binary, Diagnostic),
         To_Unbounded_String (Old_Name),
         To_Unbounded_String (New_Name),
         To_Unbounded_String (Extra),
         View);

      --  The proved rows select byte spans. Copy the lexer colours across
      --  the expanded escape sequences while both token buffers are alive.
      procedure Colour (Item : Row; Raw : String; Full_Styles : Tokens_Ref) is
         Styles : constant Tokens_Ref :=
           new Tokens'(1 .. Length (Item.Text) => Normal);
         Pos    : Positive := 2;
      begin
         for P in Item.First .. Item.Last loop
            for K in 0 .. Review_Text.Width (Raw (P)) - 1 loop
               Styles (Pos + K) := Full_Styles (P);
            end loop;
            Pos := Pos + Review_Text.Width (Raw (P));
         end loop;
         Account (Work, Item, Styles);
      end Colour;
   begin
      Work.Used := Work.Used + 1;
      if not Fits (Info) then
         raise Constraint_Error with "display text exceeds input limit";
      end if;
      if Info.Kind /= Text_Change then
         File.Items := new Review_Assembly.Rows'(Headers (Info));
         File.Last := File.Items'Length;
         for Item of File.Items.all loop
            Account (Work, Item);
         end loop;
         return;
      end if;
      A := new Text_Lines.Boundaries (0 .. Text_Lines.Line_Count (Old));
      B := new Text_Lines.Boundaries (0 .. Text_Lines.Line_Count (New_Text));
      Names := new Sequence (1 .. A'Last + B'Last);
      Old_IDs := new Sequence (1 .. A'Last);
      New_IDs := new Sequence (1 .. B'Last);
      S := new Script (Names'Range);
      -- The generic anchor/traceback engines use bounded local scratch. Its
      -- size is proportional to the line count, so give this call a matching
      -- worker stack rather than depend on the host's fixed process stack.
      declare
         task Worker
           with
             Storage_Size =>
               2
               **20
               + 128
                 * (Long_Long_Integer (A'Last) + Long_Long_Integer (B'Last))is
            entry Run;
         end Worker;
         task body Worker is
         begin
            accept Run do
               Text_Diffs.Compare
                 (Old,
                  New_Text,
                  A.all,
                  B.all,
                  Names.all,
                  Old_IDs.all,
                  New_IDs.all,
                  S.all,
                  Last,
                  Method);
            end Run;
         end Worker;
      begin
         Worker.Run;
      end;
      Visible := new Diff_Hunks.Mask (1 .. Last);
      H := new Diff_Hunks.Hunks (1 .. Last);
      Old_Buffer := new Tui.Text.Buffer (1 .. Old'Length);
      New_Buffer := new Tui.Text.Buffer (1 .. New_Text'Length);
      Tui.Text.To_Buffer (Old, Old_Buffer.all);
      Tui.Text.To_Buffer (New_Text, New_Buffer.all);
      Old_Styles := new Tokens (1 .. Old'Length);
      New_Styles := new Tokens (1 .. New_Text'Length);
      Highlight
        (Old_Buffer.all,
         Source_Syntax.Path_Language (Old_Name),
         Old_Styles.all);
      Highlight
        (New_Buffer.all,
         Source_Syntax.Path_Language (New_Name),
         New_Styles.all);
      Review_Assembly.Diffs.Build
        (Info,
         Old,
         New_Text,
         A.all,
         B.all,
         S (1 .. Last),
         Context,
         Visible.all,
         H.all,
         H_Last,
         File);
      for Item of File.Items (1 .. File.Last) loop
         if Item.First = 0 then
            Account (Work, Item);
         elsif Item.Kind = Review_Style.Removed then
            Colour (Item, Old, Old_Styles);
         else
            Colour (Item, New_Text, New_Styles);
         end if;
      end loop;
      Free_Ends (A);
      Free_Ends (B);
      Free_Sequence (Names);
      Free_Sequence (Old_IDs);
      Free_Sequence (New_IDs);
      Free_Script (S);
      Free_Mask (Visible);
      Free_Hunks (H);
      Free_Tokens (Old_Styles);
      Free_Tokens (New_Styles);
      Free_Buffer (Old_Buffer);
      Free_Buffer (New_Buffer);
   end Add_File;
end Review_Documents;
