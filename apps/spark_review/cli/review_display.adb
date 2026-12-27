with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Tui.UTF8;
with Ada.Unchecked_Deallocation;
with Source_Syntax.Lexing;
with Review_Navigation;
with Tui.Surface;           use Tui.Surface;
with Tui.Pager.View;
with Tui.Pager.Render;
with Tui.Pager.Layout;
with Tui.Term.Event_Loop;
with Tui.Input;
with Tui.Text;
with Text_File_IO;

package body Review_Display
  with SPARK_Mode => Off
is
   use Source_Syntax.Lexing;
   use type Review_Documents.Tokens_Ref;
   use Review_Style;
   ESC : constant Character := ASCII.ESC;
   function Number (N : Natural) return String is
      S : constant String := N'Image;
   begin
      return S (S'First + 1 .. S'Last);
   end Number;
   function SGR
     (C : Tui.Surface.Color; Background : Boolean := False) return String is
   begin
      return
        ESC
        & "["
        & (if Background then "48;2;" else "38;2;")
        & Number (C.R)
        & ";"
        & Number (C.G)
        & ";"
        & Number (C.B)
        & "m";
   end SGR;
   procedure Show
     (D            : Review_Documents.Document;
      Scheme       : Review_Style.Theme;
      Pager, Color : Boolean)
   is
      Doc                             : Tui.Text.Doc_Ref;
      type Buffer_Ref is access Tui.Text.Buffer;
      procedure Free_Buffer is new
        Ada.Unchecked_Deallocation (Tui.Text.Buffer, Buffer_Ref);
      Input                           : Buffer_Ref;
      V                               : Tui.Pager.View.Viewport;
      Pattern, Saved_Pattern, Message : Unbounded_String;
      Prompt                          : Boolean := False;
      Last_Hit, Last_Jump             : Natural := 0;
      type Markers_Ref is access Review_Navigation.Markers;
      procedure Free_Markers is new
        Ada.Unchecked_Deallocation (Review_Navigation.Markers, Markers_Ref);
      Files, Hunks, Alternatives      : Markers_Ref;
      Alternative_Count               : Natural := 0;
      Total                           : constant Tui.Text.Line_Total :=
        D.Rows'Length;

      procedure Search (Forward : Boolean; Again : Boolean) is
         P     : constant Tui.Text.Buffer :=
           Tui.Text.To_Buffer (To_String (Pattern));
         From  : constant Natural :=
           (if Again and then Last_Hit > 0 then Last_Hit else V.Top);
         Found : Boolean := False;
         Line  : Natural := 0;
      begin
         if P'Length = 0 or else Total = 0 then
            return;
         end if;
         Review_Navigation.Find
           (Doc.Bytes, Doc.Idx, P, V, From, Forward, Again, Found, Line);
         if Found then
            Last_Hit := Line;
            Last_Jump := 0;
            Message := To_Unbounded_String ("match at line " & Number (Line));
         else
            Message := To_Unbounded_String ("pattern not found");
         end if;
      end Search;

      procedure Jump (Marks : Markers_Ref; Label : String; Forward : Boolean)
      is
         From   : constant Tui.Text.Line_Number :=
           (if Last_Jump > 0 then Last_Jump else V.Top);
         Target : constant Natural :=
           Review_Navigation.Jump (Marks.all, From, Forward);
      begin
         if Target > 0 then
            Last_Jump := Target;
            Last_Hit := 0;
            Review_Navigation.Go_To (V, Total, Target);
         else
            Message := To_Unbounded_String ("no further " & Label);
         end if;
      end Jump;

      procedure Paint (S : in out Tui.Surface.Surface) is
         use Tui.Pager;
      begin
         if S.Rows = 0 or else S.Cols = 0 then
            return;
         end if;
         Tui.Pager.View.Set_Size
           (V, Natural (S.Rows) - 1, Natural (S.Cols), Total);
         Tui.Pager.Render.Draw (S, Doc.Bytes, Doc.Idx, V);
         for R in Row_Index range 1 .. S.Rows - 1 loop
            declare
               N : constant Natural := V.Top + Natural (R) - 1;
            begin
               if N <= Total and then Color then
                  declare
                     Item   : constant Review_Documents.Row := D.Rows (N);
                     Styles : constant Review_Documents.Tokens_Ref :=
                       D.Styles (N);
                     Span   : constant Tui.Text.Span :=
                       Tui.Text.Line_Span (Doc.Idx, N);
                     Line   : Tui.Text.Buffer renames
                       Doc.Bytes (Span.Start .. Span.Start + Span.Length - 1);
                     Pos    : Natural := Line'First;
                     Col    : Natural := 0;
                  begin
                     Review_Style.Paint_Row
                       (S,
                        R,
                        Foreground
                          ((if Item.Metadata then Number else Normal), Scheme),
                        Review_Style.Background (Item.Kind, Scheme));
                     if Styles /= null then
                        while Pos <= Line'Last
                          and then Col < V.Left + Natural (S.Cols)
                        loop
                           declare
                              Unit  : constant Tui.Pager.Layout.Unit :=
                                Tui.Pager.Layout.Decode_At
                                  (Line, Pos, Col, Default_Tab_Width);
                              First : constant Natural :=
                                Natural'Max (Col, V.Left);
                              Last  : constant Natural :=
                                Natural'Min
                                  (Col + Unit.Columns,
                                   V.Left + Natural (S.Cols));
                           begin
                              if Last > First then
                                 Review_Style.Foreground_Span
                                   (S,
                                    R,
                                    First - V.Left + 1,
                                    Last - V.Left,
                                    Foreground
                                      (Styles (Pos - Line'First + 1), Scheme));
                              end if;
                              Pos := Pos + Unit.Bytes;
                              Col := Col + Unit.Columns;
                           end;
                        end loop;
                     end if;
                  end;
               end if;
            end;
         end loop;
         declare
            Status   : constant String :=
              (if Prompt
               then "/" & To_String (Pattern)
               elsif Length (Message) > 0
               then To_String (Message)
               else
                 "spark-review  "
                 & Number (V.Top)
                 & "/"
                 & Number (Total)
                 & (if Alternative_Count > 0
                    then "  a/A alternatives " & Number (Alternative_Count)
                    else "")
                 & "  q quit  / search  n/N  [/] hunk  {/} file");
            Bytes    : constant Tui.Text.Buffer := Tui.Text.To_Buffer (Status);
            Index    : Tui.Text.Index (1);
            Bar      : Tui.Surface.Surface := Blank (1, S.Cols);
            Bar_View : Tui.Pager.View.Viewport;
         begin
            Tui.Text.Build (Index, Bytes);
            Tui.Pager.Render.Draw (Bar, Bytes, Index, Bar_View);
            for C in Col_Index range 1 .. S.Cols loop
               Set
                 (S,
                  S.Rows,
                  C,
                  (Get (Bar, 1, C)
                   with delta
                     Attributes => (Inverse => True, others => False)));
            end loop;
         end;
      end Paint;

      procedure On_Key
        (Event : Tui.Input.Key_Event; Dirty : out Boolean; Quit : out Boolean)
      is
         use Tui.Input;
         C : constant Natural := Event.Code;
         procedure Move (Action : Review_Navigation.Command) is
         begin
            Review_Navigation.Move (V, Total, Action);
            Last_Hit := 0;
            Last_Jump := 0;
         end Move;
      begin
         Dirty := True;
         Quit := False;
         Message := Null_Unbounded_String;
         if Event.Kind = Char
           and then Event.Mods.Ctrl
           and then C in Character'Pos ('c') | Character'Pos ('C')
         then
            Quit := True;
            return;
         end if;
         if Prompt then
            if Event.Kind = Escape then
               Pattern := Saved_Pattern;
               Prompt := False;
            elsif Event.Kind = Enter then
               Prompt := False;
               Last_Hit := 0;
               Search (True, False);
            elsif Event.Kind = Backspace then
               if Length (Pattern) > 0 then
                  declare
                     P : constant String := To_String (Pattern);
                     N : Natural := P'Last;
                  begin
                     while N > 1
                       and then Character'Pos (P (N)) in 16#80# .. 16#BF#
                     loop
                        N := N - 1;
                     end loop;
                     Pattern := To_Unbounded_String (P (1 .. N - 1));
                  end;
               end if;
            elsif Event.Kind = Char
              and then not Event.Mods.Ctrl
              and then C >= 32
            then
               declare
                  Bytes : constant String :=
                    Tui.UTF8.Encode (Wide_Wide_Character'Val (C));
               begin
                  if Length (Pattern) + Bytes'Length <= 256 then
                     Append (Pattern, Bytes);
                  end if;
               end;
            end if;
            return;
         end if;
         if Event.Kind = Char then
            if C = Character'Pos ('q') then
               Quit := True;
            elsif C = Character'Pos ('/') then
               Saved_Pattern := Pattern;
               Pattern := Null_Unbounded_String;
               Prompt := True;
            elsif C = Character'Pos ('n') then
               Search (True, True);
            elsif C = Character'Pos ('N') then
               Search (False, True);
            elsif C = Character'Pos (']') then
               Jump (Hunks, "hunk", True);
            elsif C = Character'Pos ('[') then
               Jump (Hunks, "hunk", False);
            elsif C = Character'Pos ('}') then
               Jump (Files, "file", True);
            elsif C = Character'Pos ('{') then
               Jump (Files, "file", False);
            elsif C = Character'Pos ('a') or else C = Character'Pos ('A') then
               Jump (Alternatives, "alternative", C = Character'Pos ('a'));
            elsif C = Character'Pos ('j') then
               Move (Review_Navigation.Line_Down);
            elsif C = Character'Pos ('k') then
               Move (Review_Navigation.Line_Up);
            elsif C = Character'Pos ('h') then
               Move (Review_Navigation.Col_Left);
            elsif C = Character'Pos ('l') then
               Move (Review_Navigation.Col_Right);
            elsif C = Character'Pos ('g') then
               Move (Review_Navigation.To_Top);
            elsif C = Character'Pos ('G') then
               Move (Review_Navigation.To_Bottom);
            elsif C = Character'Pos (' ') or else C = Character'Pos ('f') then
               Move (Review_Navigation.Page_Down);
            elsif C = Character'Pos ('b') then
               Move (Review_Navigation.Page_Up);
            elsif C = Character'Pos ('d') then
               Move (Review_Navigation.Half_Down);
            elsif C = Character'Pos ('u') then
               Move (Review_Navigation.Half_Up);
            else
               Dirty := False;
            end if;
         else
            case Event.Kind is
               when Up           =>
                  Move (Review_Navigation.Line_Up);

               when Down | Enter =>
                  Move (Review_Navigation.Line_Down);

               when Left         =>
                  Move (Review_Navigation.Col_Left);

               when Right        =>
                  Move (Review_Navigation.Col_Right);

               when Home         =>
                  Move (Review_Navigation.To_Top);

               when End_Key      =>
                  Move (Review_Navigation.To_Bottom);

               when Page_Up      =>
                  Move (Review_Navigation.Page_Up);

               when Page_Down    =>
                  Move (Review_Navigation.Page_Down);

               when Escape       =>
                  Quit := True;

               when others       =>
                  Dirty := False;
            end case;
         end if;
      end On_Key;
   begin
      if Total = 0 then
         return;
      end if;
      if not Pager then
         for N in D.Rows'Range loop
            declare
               Item   : Review_Documents.Row renames D.Rows (N);
               Styles : constant Review_Documents.Tokens_Ref := D.Styles (N);
            begin
               if Color then
                  declare
                     Text      : constant String := To_String (Item.Text);
                     Last_Kind : Token_Kind :=
                       (if Item.Metadata then Number else Normal);
                     Run_Start : Positive := 1;
                     Encoded   : Unbounded_String :=
                       To_Unbounded_String
                         (SGR
                            (Review_Style.Background (Item.Kind, Scheme), True)
                          & SGR (Foreground (Last_Kind, Scheme)));
                  begin
                     for I in Text'Range loop
                        if Styles /= null and then Styles (I) /= Last_Kind then
                           Append (Encoded, Text (Run_Start .. I - 1));
                           Last_Kind := Styles (I);
                           Append
                             (Encoded, SGR (Foreground (Last_Kind, Scheme)));
                           Run_Start := I;
                        end if;
                     end loop;
                     Append
                       (Encoded,
                        Text (Run_Start .. Text'Last)
                        & ESC
                        & "[K"
                        & ESC
                        & "[0m"
                        & ASCII.LF);
                     Text_File_IO.Print (To_String (Encoded));
                  end;
               else
                  Text_File_IO.Print (To_String (Item.Text));
                  Text_File_IO.Print ([1 => ASCII.LF]);
               end if;
            end;
         end loop;
         return;
      end if;
      Input := new Tui.Text.Buffer (1 .. Length (D.Bytes));
      Tui.Text.To_Buffer (To_String (D.Bytes), Input.all);
      Doc := Tui.Text.New_Document (Input.all);
      Free_Buffer (Input);
      if Tui.Text.Truncated (Doc.Idx)
        or else Tui.Text.Line_Count (Doc.Idx) /= Total
      then
         raise Program_Error with "document row index mismatch";
      end if;
      Files := new Review_Navigation.Markers (1 .. Total);
      Hunks := new Review_Navigation.Markers (1 .. Total);
      Alternatives := new Review_Navigation.Markers (1 .. Total);
      for I in 1 .. Total loop
         Files (I) := D.Rows (I).File_Start;
         Hunks (I) := D.Rows (I).Hunk_Start;
         Alternatives (I) := D.Rows (I).Alternative_Start;
         if Alternatives (I) then
            Alternative_Count := Alternative_Count + 1;
         end if;
      end loop;
      Tui.Term.Event_Loop.Run
        (Paint'Unrestricted_Access, On_Key'Unrestricted_Access);
      Tui.Text.Free (Doc);
      Free_Markers (Files);
      Free_Markers (Hunks);
      Free_Markers (Alternatives);
   end Show;
end Review_Display;
