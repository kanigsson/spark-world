package body Tui.Pager.Search
  with SPARK_Mode => On
is

   ------------------
   -- Line_Matches --
   ------------------

   function Line_Matches
     (Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      Pattern : Tui.Text.Buffer;
      N       : Line_Number) return Boolean is
   begin
      return Contains (Content, Pattern, Tui.Text.Line_Span (Index, N));
   end Line_Matches;

   ----------
   -- Find --
   ----------

   procedure Find
     (Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      Pattern : Tui.Text.Buffer;
      From    : Line_Number;
      Forward : Boolean;
      Found   : out Boolean;
      Line    : out Line_Number)
   is
      Count : constant Line_Total := Tui.Text.Line_Count (Index);
   begin
      Found := False;
      Line := From;

      if Forward then
         for L in From .. Count loop
            if Line_Matches (Content, Index, Pattern, L) then
               Found := True;
               Line := L;
               return;
            end if;
            pragma
              Loop_Invariant
                (for all N in From .. L =>
                   not Line_Matches (Content, Index, Pattern, N));
         end loop;
      else
         for L in reverse 1 .. From loop
            if Line_Matches (Content, Index, Pattern, L) then
               Found := True;
               Line := L;
               return;
            end if;
            pragma
              Loop_Invariant
                (for all N in L .. From =>
                   not Line_Matches (Content, Index, Pattern, N));
         end loop;
      end if;
   end Find;

end Tui.Pager.Search;
