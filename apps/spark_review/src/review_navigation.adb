package body Review_Navigation
  with SPARK_Mode
is
   procedure Move
     (V : in out Viewport; Total : Tui.Text.Line_Total; Action : Command) is
   begin
      case Action is
         when Line_Up   =>
            Scroll_Up (V, 1);

         when Line_Down =>
            Scroll_Down (V, Total, 1);

         when Page_Up   =>
            Tui.Pager.View.Page_Up (V);

         when Page_Down =>
            Tui.Pager.View.Page_Down (V, Total);

         when Half_Up   =>
            Half_Page_Up (V);

         when Half_Down =>
            Half_Page_Down (V, Total);

         when To_Top    =>
            Go_Top (V);

         when To_Bottom =>
            Go_Bottom (V, Total);

         when Col_Left  =>
            Scroll_Left (V, 8);

         when Col_Right =>
            Scroll_Right (V, 8);
      end case;
   end Move;
   procedure Go_To
     (V : in out Viewport; Total : Tui.Text.Line_Total; Line : Positive) is
   begin
      V.Top := Natural'Min (Line, Max_Top (Total, V.Height));
   end Go_To;
   procedure Find
     (Content       : Tui.Text.Buffer;
      Index         : Tui.Text.Index;
      Pattern       : Tui.Text.Buffer;
      V             : in out Viewport;
      From          : Tui.Text.Line_Number;
      Forward, Skip : Boolean;
      Found         : out Boolean;
      Line          : out Natural)
   is
      Total : constant Tui.Text.Line_Total := Tui.Text.Line_Count (Index);
      Start : Tui.Text.Line_Number := From;
      Match : Tui.Text.Line_Number;
   begin
      Found := False;
      Line := 0;
      if Total = 0 then
         return;
      end if;
      if Skip then
         if Forward then
            if From = Total then
               return;
            end if;
            Start := From + 1;
         else
            if From = 1 then
               return;
            end if;
            Start := From - 1;
         end if;
      end if;
      Tui.Pager.Search.Find
        (Content, Index, Pattern, Start, Forward, Found, Match);
      if Found then
         Line := Match;
         Go_To (V, Total, Match);
      end if;
   end Find;

   function Jump
     (Marks : Markers; From : Tui.Text.Line_Number; Forward : Boolean)
      return Natural is
   begin
      if Forward then
         for I in From + 1 .. Marks'Last loop
            if Marks (I) then
               return I;
            end if;
            pragma
              Loop_Invariant (for all K in From + 1 .. I => not Marks (K));
         end loop;
      else
         for I in reverse 1 .. From - 1 loop
            if Marks (I) then
               return I;
            end if;
            pragma
              Loop_Invariant (for all K in I .. From - 1 => not Marks (K));
         end loop;
      end if;
      return 0;
   end Jump;
end Review_Navigation;
