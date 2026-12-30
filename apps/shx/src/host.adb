with Drafts;
with Ada.Characters.Conversions;
with Editing; use Editing;
with Editor;
with Keymap;
with Transactions;
with History;
with Layout;
with Screen;
with Source_Syntax.Lexing;
with Storage;
with Tui.Text;
with Tui.UTF8;

package body Host is
   use type Layout.Options, Storage.Recovery, Keymap.Request, Editor.IO_Result;
   W            : Transactions.Book;
   C            : Editor.Controls;
   Paste        : Editor.Paste_State;
   Found        : Storage.Recovery;
   Draft        : History.Document;
   L            : Layout.Maps;
   Indexed_Id   : Long_Long_Integer := -1;
   Indexed_Cols : Layout.Extent := 1;
   Indexed_Opts : Layout.Options;
   View         : Layout.Window;
   Colors       : Screen.Palette_Map;

   package Lex renames Source_Syntax.Lexing;
   Bytes   : Tui.Text.Buffer (1 .. 4 * Max);
   Styles  : Lex.Tokens (Bytes'Range);
   Offset  : array (1 .. Max) of Positive;
   Cached  : Long_Long_Integer := -1;
   Palette : constant array (Lex.Token_Kind) of Tui.Surface.Color :=
     [Lex.Normal  => Tui.Surface.Default_Color,
      Lex.Keyword => Screen.Ink (141),
      Lex.Number  => Screen.Ink (215),
      Lex.Quoted  => Screen.Ink (150),
      Lex.Comment => Screen.Ink (109)];

   procedure Highlight (Name : String) is
      Size : Natural := 0;
   begin
      for I in 1 .. W.Doc.N loop
         Offset (I) := Size + 1;
         if Wide_Wide_Character'Pos (Element (W.Doc.B, I)) < 128 then
            Size := Size + 1;
            Bytes (Size) := Wide_Wide_Character'Pos (Element (W.Doc.B, I));
         else
            for Byte of Tui.UTF8.Encode (Element (W.Doc.B, I)) loop
               Size := Size + 1;
               Bytes (Size) := Character'Pos (Byte);
            end loop;
         end if;
      end loop;
      Lex.Highlight
        (Bytes (1 .. Size),
         Source_Syntax.Path_Language (Name),
         Styles (1 .. Size));
      for I in 1 .. W.Doc.N loop
         Colors (I) := Palette (Styles (Offset (I)));
      end loop;
      Cached := W.Doc.Id;
   end Highlight;

   function Current_Layout (Cols : Layout.Extent) return Boolean
   is (Indexed_Id = W.Doc.Id
       and Indexed_Cols = Cols
       and Indexed_Opts = C.Settings);

   procedure Reindex (Cols : Layout.Extent) is
   begin
      Layout.Arrange (W.Doc, L, Cols, C.Settings);
      Indexed_Id := W.Doc.Id;
      Indexed_Cols := Cols;
      Indexed_Opts := C.Settings;
   end Reindex;

   procedure Paint
     (Frame : in out Tui.Surface.Surface; Name : String; Failed : Boolean) is
   begin
      if W.Doc.Id /= Cached then
         Highlight (Name);
      end if;
      if not Current_Layout (Positive (Frame.Cols)) then
         Reindex (Positive (Frame.Cols));
      end if;
      Screen.Paint
        (Frame,
         W.Doc,
         L,
         Colors,
         (C,
          Transactions.Modified (W),
          Found = Drafts.Changed,
          Failed,
          W.Register.N),
         View,
         Ada.Characters.Conversions.To_Wide_Wide_String (Name));
   end Paint;

   procedure Open (Name : String) is
   begin
      if Name'Length > 4096 then
         raise Storage.File_Error with "path too long";
      end if;
      Storage.Open (Name, W.Doc.B, W.Doc.N, Found);
      C := Editor.Initial (Found /= Drafts.None);
   end Open;

   function E_Ink return Boolean
   is (C.E_Ink);

   function Pending return Boolean
   is (W.Pending);
   procedure Draft_IO (Req : Keymap.Request) is
   begin
      if Req = Keymap.Write_Draft then
         Storage.Snapshot (W.Doc.B, W.Doc.N, W.Doc.S);
      else
         Storage.Discard;
      end if;
   end Draft_IO;
   procedure Checkpoint is
   begin
      if Pending then
         Draft_IO (Keymap.Checkpoint (Transactions.Modified (W)));
         Editor.Checkpointed (W);
      end if;
   end Checkpoint;

   procedure Handle
     (Event : Tui.Input.Key_Event;
      Rows  : Tui.Surface.Row_Index;
      Quit  : out Boolean)
   is
      Req     : Keymap.Request;
      Outcome : Transactions.Outcome;
      Result  : Editor.IO_Result := Editor.Success;
   begin
      --  A burst can contain edits followed by a motion or a view
      --  command before the next repaint.
      if Editor.Needs_Layout
           (Keymap.Base (C.Input, Event, Paste.Active),
            Keymap.Decode (C.Input, Event, Paste.Active))
      then
         if not Current_Layout (Indexed_Cols) then
            Reindex (Indexed_Cols);
         end if;
         pragma Assert (Layout.Arranged (W.Doc, L, Indexed_Cols, C.Settings));
      end if;
      Editor.Handle
        (W,
         C,
         Paste,
         L.Visual,
         Positive (Rows),
         View.Top,
         Event,
         Req,
         Outcome);
      Quit := False;
      if Req = Keymap.Stay then
         return;
      end if;
      if Req = Keymap.Quit then
         Quit := True;
         return;
      end if;
      begin
         case Req is
            when Keymap.Save | Keymap.Save_Quit
            =>
               Storage.Save (W.Doc.B, W.Doc.N);
               Result := Editor.Cleanup_Failed;
               Storage.Discard;
               Result := Editor.Success;

            when Keymap.Read_Draft
            =>
               Storage.Restore (Draft.B, Draft.N, Draft.S);
               Editor.Accept_Draft (W, C, Draft);
               return;

            when Keymap.Write_Draft | Keymap.Remove_Draft | Keymap.Drop_Draft
            =>
               Draft_IO (Req);

            when others
            =>
               null;
         end case;
      exception
         when Storage.Conflict =>
            Result := Editor.Stale;
         when Storage.File_Error =>
            if Result /= Editor.Cleanup_Failed then
               Result := Editor.Failed;
            end if;
      end;
      Editor.Complete (W, C, Req, Result);
      Quit := Editor.Should_Quit (Req, Result);
   end Handle;
end Host;
