with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Review_Text;
with Source_Syntax;
with Text_Lines;
with Spark_Diffs;
with Diff_Hunks;
with Unified_Syntax;
with Tui.Text;

package body Review_Documents
  with SPARK_Mode => Off
is
   use Source_Syntax.Lexing;
   use Spark_Diffs;
   type String_Ref is access String;
   procedure Free_String is new
     Ada.Unchecked_Deallocation (String, String_Ref);
   procedure Free_Tokens is new
     Ada.Unchecked_Deallocation (Tokens, Tokens_Ref);

   function Safe (Text : String) return String is
      Input, Output : String_Ref;
      Last          : Natural;
      Result        : Unbounded_String;
   begin
      if Text'Length > Review_Text.Max_Input then
         raise Constraint_Error with "display text exceeds input limit";
      end if;
      Input := new String (1 .. Text'Length);
      Output := new String (1 .. 4 * Text'Length);
      Input.all := Text;
      Review_Text.Escape (Input.all, Output.all, Last);
      Result := To_Unbounded_String (Output (1 .. Last));
      Free_String (Input);
      Free_String (Output);
      return To_String (Result);
   end Safe;

   procedure Append
     (D          : in out Document;
      Text       : String;
      Kind       : Review_Style.Polarity := Review_Style.Context;
      Styles     : Tokens_Ref := null;
      File_Start : Boolean := False;
      Hunk_Start : Boolean := False;
      Metadata   : Boolean := False) is
   begin
      if Length (D.Bytes) > 64 * 1024 * 1024 - Text'Length - 1
        or else Natural (D.Rows.Length) = Tui.Text.Max_Lines
      then
         raise Constraint_Error with "diff document exceeds display limit";
      end if;
      if (for some C of Text => C = ASCII.LF or else C = ASCII.ESC) then
         raise Program_Error with "unescaped display row";
      end if;
      D.Rows.Append
        (Row'
           (To_Unbounded_String (Text),
            Styles,
            Kind,
            File_Start,
            Hunk_Start,
            Metadata));
      Ada.Strings.Unbounded.Append (D.Bytes, Text);
      Ada.Strings.Unbounded.Append (D.Bytes, ASCII.LF);
   end Append;

   procedure Add_Message (D : in out Document; Message : String) is
      First : Positive := Message'First;
      Last  : Natural := Message'Last;
      Stop  : Natural;
   begin
      --  Git's log format adds a newline even if the message has its own.
      while Last >= First and then Message (Last) = ASCII.LF loop
         Last := Last - 1;
      end loop;
      if Last < First then
         return;
      end if;
      while First <= Last loop
         Stop := Text_Lines.Next_End (Message (First .. Last), First - 1);
         Append
           (D,
            Safe (Message (First .. (if Stop = Last then Stop else Stop - 1))),
            Metadata => First = Message'First);
         First := Stop + 1;
      end loop;
      Append (D, "");
   end Add_Message;

   procedure Add_File
     (D                                 : in out Document;
      Old, New_Text, Old_Name, New_Name : String;
      Context                           : Natural;
      Method                            : Text_Diffs.Algorithm;
      Force_Header                      : Boolean := False;
      Binary                            : Boolean := False;
      Extra                             : String := "")
   is
      type Ends_Ref is access Text_Lines.Boundaries;
      type Sequence_Ref is access Sequence;
      type Script_Ref is access Script;
      type Mask_Ref is access Diff_Hunks.Mask;
      type Hunks_Ref is access Diff_Hunks.Hunks;
      type Buffer_Ref is access Tui.Text.Buffer;
      procedure Free_Ends is new
        Ada.Unchecked_Deallocation (Text_Lines.Boundaries, Ends_Ref);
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

      procedure Add_Source_Line
        (E           : Edit;
         Raw         : String;
         Ends        : Text_Lines.Boundaries;
         Full_Styles : Tokens_Ref;
         I           : Positive)
      is
         First      : constant Positive := Ends (I - 1) + 1;
         Stop       : Natural := Ends (I);
         Missing_LF : Boolean;
         Prefix     : constant Character :=
           (case E.Kind is
              when Keep   => ' ',
              when Delete => '-',
              when Insert => '+');
         Kind       : constant Review_Style.Polarity :=
           (case E.Kind is
              when Keep   => Review_Style.Context,
              when Delete => Review_Style.Removed,
              when Insert => Review_Style.Added);
         Input      : String_Ref := new String (1 .. Stop - First + 1);
         Output     : String_Ref := new String (1 .. 1 + 4 * Input'Length);
         Last       : Natural;
      begin
         Input.all := Raw (First .. Stop);
         Review_Text.Line_Image
           (Input.all, Prefix, Output.all, Last, Missing_LF);
         if not Missing_LF then
            Stop := Stop - 1;
         end if;
         declare
            Styles     : constant Tokens_Ref :=
              new Tokens'(1 .. Last => Normal);
            Output_Pos : Positive := 2;
         begin
            for P in First .. Stop loop
               for K in 0 .. Review_Text.Width (Raw (P)) - 1 loop
                  Styles (Output_Pos + K) := Full_Styles (P);
               end loop;
               Output_Pos := Output_Pos + Review_Text.Width (Raw (P));
            end loop;
            Append (D, Output (1 .. Last), Kind, Styles);
         end;
         Free_String (Input);
         Free_String (Output);
         if Missing_LF then
            Append (D, "\ No newline at end of file", Metadata => True);
         end if;
      end Add_Source_Line;
      procedure Add_Source (E : Edit) is
      begin
         if E.Kind = Delete then
            Add_Source_Line (E, Old, A.all, Old_Styles, E.Source + 1);
         else
            Add_Source_Line (E, New_Text, B.all, New_Styles, E.Target + 1);
         end if;
      end Add_Source;
   begin
      if Old = New_Text and then not Force_Header then
         return;
      end if;
      Append
        (D,
         "diff --git a/" & Safe (Old_Name) & " b/" & Safe (New_Name),
         File_Start => True,
         Metadata   => True);
      if Extra /= "" then
         Append (D, Safe (Extra), Metadata => True);
      end if;
      if Binary
        or else (for some C of Old => C = ASCII.NUL)
        or else (for some C of New_Text => C = ASCII.NUL)
      then
         Append (D, "Binary file change", Metadata => True);
         return;
      end if;
      if Old = New_Text then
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
      Diff_Hunks.Mark (S (1 .. Last), Context, Visible.all);
      Diff_Hunks.Group (Visible.all, H.all, H_Last);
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
      Append
        (D,
         "--- "
         & (if Old_Name = "/dev/null"
            then Old_Name
            else "a/" & Safe (Old_Name)),
         Metadata => True);
      Append
        (D,
         "+++ "
         & (if New_Name = "/dev/null"
            then New_Name
            else "b/" & Safe (New_Name)),
         Metadata => True);
      for G of H (1 .. H_Last) loop
         Append
           (D,
            Unified_Syntax.Image
              ((S (G.First).Source,
                Source_After (S (G.Last)) - S (G.First).Source),
               (S (G.First).Target,
                Target_After (S (G.Last)) - S (G.First).Target)),
            Hunk_Start => True,
            Metadata   => True);
         for I in G.First .. G.Last loop
            Add_Source (S (I));
         end loop;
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
