with Tui.Text;
with Tui.Surface; use Tui.Surface;
with Tui.Pager.View;
with Tui.Pager.Render;
with Test_Checks; use Test_Checks;

procedure Test_Pager_Layout is
   procedure Compare (Input : String) is
      Content  : constant Tui.Text.Buffer := Tui.Text.To_Buffer (Input);
      Idx      : Tui.Text.Index (1);
      Expanded : String (1 .. 64) := (others => ' ');
      Length   : Natural := 0;
      S        : Surface := Blank (1, 5);
      V        : Tui.Pager.View.Viewport;
   begin
      Tui.Text.Build (Idx, Content);
      for C of Input loop
         if C = ASCII.HT then
            Length := Length + 8 - Length mod 8;
         elsif C in ' ' .. '~' then
            Length := Length + 1;
            Expanded (Length) := C;
         end if;
      end loop;
      for Left in 0 .. 10 loop
         V.Left := Left;
         Tui.Pager.Render.Draw (S, Content, Idx, V);
         for C in Col_Index range 1 .. 5 loop
            Check
              (Get (S, 1, C).Glyph
               = Wide_Wide_Character'Val
                   (Character'Pos (Expanded (Left + Natural (C)))),
               "independent tab/ASCII layout");
         end loop;
      end loop;
   end Compare;
   function Decode (Code, N : Natural) return String is
      R        : String (1 .. N);
      K        : Natural := Code;
      Alphabet : constant String := "a" & ASCII.HT & ASCII.ESC;
   begin
      for I in R'Range loop
         R (I) := Alphabet (K mod 3 + 1);
         K := K / 3;
      end loop;
      return R;
   end Decode;
begin
   Start ("test_pager_layout");
   for N in 0 .. 5 loop
      for Code in 0 .. 3**N - 1 loop
         Compare (Decode (Code, N));
      end loop;
   end loop;
   declare
      --  CJK head straddles the left/right clipping edge; an invalid lead is
      --  U+FFFD and a combining accent does not consume a column.
      Content  : constant Tui.Text.Buffer :=
        Tui.Text.To_Buffer
          (Character'Val (16#E4#)
           & Character'Val (16#B8#)
           & Character'Val (16#80#)
           & "x"
           & Character'Val (16#CC#)
           & Character'Val (16#81#)
           & Character'Val (16#FF#));
      Idx      : Tui.Text.Index (1);
      S        : Surface := Blank (2, 1);
      V        : Tui.Pager.View.Viewport;
      Expected : constant array (0 .. 4) of Natural :=
        (16#4E00#, 32, Character'Pos ('x'), 16#FFFD#, 32);
   begin
      Tui.Text.Build (Idx, Content);
      for Left in Expected'Range loop
         V.Left := Left;
         Tui.Pager.Render.Draw (S, Content, Idx, V);
         Check
           (Wide_Wide_Character'Pos (Get (S, 1, 1).Glyph) = Expected (Left),
            "wide/invalid/combining clipping");
         Check (Get (S, 2, 1) = Blank_Cell, "trailing row is blank");
      end loop;
   end;
   Report;
end Test_Pager_Layout;
