--  Behavioural tests for Tui.Pager.Engine — the roadmap's "done when" for the
--  engine: scrolling, search and resize validated PURELY by rendering into a
--  Surface and asserting on the cells, with no terminal anywhere in sight. This
--  is the payoff of "rendering is data".

with Ada.Text_IO;            use Ada.Text_IO;
with Ada.Characters.Latin_1; use Ada.Characters.Latin_1;
with Test_Checks;            use Test_Checks;
with Tui.Surface;            use Tui.Surface;
with Tui.Text;
with Tui.Pager.Engine;

procedure Test_Engine is

   package PE renames Tui.Pager.Engine;
   use type PE.Effect;

   function Row_Text (Surf : Surface; R : Row_Index) return String is
      S : String (1 .. Natural (Surf.Cols));
   begin
      for C in 1 .. Surf.Cols loop
         declare
            P : constant Natural :=
              Wide_Wide_Character'Pos (Get (Surf, R, C).Glyph);
         begin
            S (Natural (C)) :=
              (if P in 32 .. 126 then Character'Val (P) else '?');
         end;
      end loop;
      return S;
   end Row_Text;

   --  Eight clearly-distinguishable lines; no trailing newline on the last.
   Content : constant Tui.Text.Buffer :=
     Tui.Text.To_Buffer
       ("alpha"
        & LF
        & "bravo"
        & LF
        & "charlie"
        & LF
        & "delta"
        & LF
        & "echo"
        & LF
        & "foxtrot"
        & LF
        & "golf"
        & LF
        & "hotel");

   Idx  : Tui.Text.Index (100);
   E    : PE.Instance;
   Surf : Surface := Blank (3, 10);   --  3-row content area, 10 cols
   Res  : PE.Effect;

   procedure Repaint is
   begin
      PE.Render (E, Surf, Content, Idx);
   end Repaint;

begin
   Start ("test_engine", Echo_Passes => True);
   Tui.Text.Scan (Idx, Content);
   Tui.Text.Seal (Idx, Content);     --  records "hotel" -> 8 lines total

   Check (Tui.Text.Line_Count (Idx) = 8, "indexed 8 lines");

   PE.Resize (E, Rows => 3, Cols => 10, Total => 8);

   ----------------------------------------------------------------- top frame
   Repaint;
   Check (Row_Text (Surf, 1) = "alpha     ", "top: row1 alpha");
   Check (Row_Text (Surf, 3) = "charlie   ", "top: row3 charlie");

   ----------------------------------------------------------------- paging
   PE.Handle (E, PE.Page_Down, Content, Idx, Res);
   Check (Res = PE.Moved, "page down reports Moved");
   Repaint;
   Check (Row_Text (Surf, 1) = "delta     ", "after page down: row1 delta");
   Check (Row_Text (Surf, 3) = "foxtrot   ", "after page down: row3 foxtrot");

   PE.Handle (E, PE.Line_Up, Content, Idx, Res);
   Check (Res = PE.Moved and then PE.Top_Line (E) = 3, "line up -> top 3");

   ----------------------------------------------------------------- bottom + clamp
   PE.Handle (E, PE.To_Bottom, Content, Idx, Res);
   Check (PE.Top_Line (E) = 6, "to bottom -> top 6 (8-3+1)");
   PE.Handle (E, PE.To_Bottom, Content, Idx, Res);
   Check (Res = PE.Unchanged, "to bottom again -> Unchanged");
   Repaint;
   Check (Row_Text (Surf, 3) = "hotel     ", "bottom: row3 hotel");

   ----------------------------------------------------------------- search fwd
   PE.Handle (E, PE.To_Top, Content, Idx, Res);
   PE.Set_Pattern (E, Tui.Text.To_Buffer ("echo"));
   Check (PE.Has_Pattern (E), "pattern set");
   PE.Handle (E, PE.Find_Next, Content, Idx, Res);
   Check (Res = PE.Search_Hit, "find 'echo' -> Search_Hit");
   Check (PE.Top_Line (E) = 5, "find 'echo' moves top to line 5");
   Repaint;
   Check (Row_Text (Surf, 1) = "echo      ", "search: row1 echo");

   ----------------------------------------------------------------- search back
   PE.Set_Pattern (E, Tui.Text.To_Buffer ("alpha"));
   PE.Handle (E, PE.Find_Prev, Content, Idx, Res);
   Check
     (Res = PE.Search_Hit and then PE.Top_Line (E) = 1,
      "find prev 'alpha' -> top 1");

   ----------------------------------------------------------------- search miss
   PE.Set_Pattern (E, Tui.Text.To_Buffer ("zzz"));
   declare
      Before : constant Tui.Text.Line_Number := PE.Top_Line (E);
   begin
      PE.Handle (E, PE.Find_Next, Content, Idx, Res);
      Check (Res = PE.Search_Miss, "find 'zzz' -> Search_Miss");
      Check (PE.Top_Line (E) = Before, "miss leaves viewport unchanged");
   end;

   ----------------------------------------------------------------- last page
   --  "golf" and "hotel" both sit on the last page, which cannot scroll a
   --  match to the top: the hit is reported as a line, and the next search
   --  continues after it rather than finding it again.
   PE.Handle (E, PE.To_Top, Content, Idx, Res);
   Check (PE.Last_Hit (E) = 0, "no hit before any search");
   PE.Set_Pattern (E, Tui.Text.To_Buffer ("o"));
   PE.Handle (E, PE.Find_Next, Content, Idx, Res);
   Check
     (Res = PE.Search_Hit and then PE.Last_Hit (E) = 2,
      "first 'o' is bravo, on line 2");
   PE.Handle (E, PE.To_Bottom, Content, Idx, Res);
   Check (PE.Last_Hit (E) = 0, "moving the viewport forgets the hit");
   PE.Set_Pattern (E, Tui.Text.To_Buffer ("golf"));
   PE.Handle (E, PE.Find_Prev, Content, Idx, Res);
   Check (Res = PE.Search_Miss, "golf is on screen, not above the top");
   PE.Handle (E, PE.To_Top, Content, Idx, Res);
   PE.Handle (E, PE.Find_Next, Content, Idx, Res);
   Check
     (Res = PE.Search_Hit
      and then PE.Top_Line (E) = 6
      and then PE.Last_Hit (E) = 7,
      "a match on the last page is below the top");
   PE.Set_Pattern (E, Tui.Text.To_Buffer ("l"));
   PE.Handle (E, PE.Find_Next, Content, Idx, Res);
   Check
     (Res = PE.Search_Hit and then PE.Last_Hit (E) = 7,
      "golf matches 'l' from the top of the last page");
   PE.Handle (E, PE.Find_Next, Content, Idx, Res);
   Check
     (Res = PE.Search_Hit and then PE.Last_Hit (E) = 8,
      "the next search continues after the hit: hotel");
   PE.Handle (E, PE.Find_Next, Content, Idx, Res);
   Check (Res = PE.Search_Miss, "and stops at the end");
   PE.Handle (E, PE.Find_Prev, Content, Idx, Res);
   Check
     (Res = PE.Search_Hit and then PE.Last_Hit (E) = 7,
      "searching back continues before the hit");

   ----------------------------------------------------------------- resize reclamp
   PE.Handle (E, PE.To_Bottom, Content, Idx, Res);   --  top = 6
   PE.Resize (E, Rows => 6, Cols => 10, Total => 8); --  Max_Top now 8-6+1 = 3
   Check (PE.Top_Line (E) = 3, "growing the view re-clamps top to 3");

   Report;
end Test_Engine;
