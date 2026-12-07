with Tui.Pager.View; use Tui.Pager.View;
with Tui.Pager.Search;
with Tui.Text;

package Review_Navigation
  with SPARK_Mode, Always_Terminates
is
   type Command is
     (Line_Up,
      Line_Down,
      Page_Up,
      Page_Down,
      Half_Up,
      Half_Down,
      To_Top,
      To_Bottom,
      Col_Left,
      Col_Right);
   function Next
     (V : Viewport; Total : Tui.Text.Line_Total; Action : Command)
      return Viewport
   is (case Action is
         when Line_Up   => (V with delta Top => Natural'Max (1, V.Top - 1)),
         when Line_Down =>
           (V
            with delta
              Top => Natural'Min (V.Top + 1, Max_Top (Total, V.Height))),
         when Page_Up   =>
           (V with delta Top => Natural'Max (1, V.Top - V.Height)),
         when Page_Down =>
           (V
            with delta
              Top =>
                Natural'Min (V.Top + V.Height, Max_Top (Total, V.Height))),
         when Half_Up   =>
           (V
            with delta
              Top =>
                Natural'Max
                  (1,
                   V.Top
                   - (if V.Height = 0
                      then 0
                      else Natural'Max (1, V.Height / 2)))),
         when Half_Down =>
           (V
            with delta
              Top =>
                Natural'Min
                  (V.Top
                   + (if V.Height = 0
                      then 0
                      else Natural'Max (1, V.Height / 2)),
                   Max_Top (Total, V.Height))),
         when To_Top    => (V with delta Top => 1),
         when To_Bottom => (V with delta Top => Max_Top (Total, V.Height)),
         when Col_Left  => (V with delta Left => Natural'Max (0, V.Left - 8)),
         when Col_Right =>
           (V with delta Left => Natural'Min (Tui.Pager.Max_Dim, V.Left + 8)))
   with Ghost;
   procedure Move
     (V : in out Viewport; Total : Tui.Text.Line_Total; Action : Command)
   with Post => V = Next (V'Old, Total, Action);

   procedure Go_To
     (V : in out Viewport; Total : Tui.Text.Line_Total; Line : Positive)
   with
     Post =>
       V
       = (V'Old
          with delta Top => Natural'Min (Line, Max_Top (Total, V.Height'Old)));

   function Eligible
     (N, From : Positive; Forward, Skip : Boolean) return Boolean
   is (if Forward
       then (if Skip then N > From else N >= From)
       else (if Skip then N < From else N <= From));
   procedure Find
     (Content       : Tui.Text.Buffer;
      Index         : Tui.Text.Index;
      Pattern       : Tui.Text.Buffer;
      V             : in out Viewport;
      From          : Tui.Text.Line_Number;
      Forward, Skip : Boolean;
      Found         : out Boolean;
      Line          : out Natural)
   with
     Pre  =>
       Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Index)
       and then Pattern'First = 1
       and then From <= Natural'Max (1, Tui.Text.Line_Count (Index)),
     Post =>
       (if Found
        then
          Line in 1 .. Tui.Text.Line_Count (Index)
          and then Eligible (Line, From, Forward, Skip)
          and then Tui.Pager.Search.Line_Matches
                     (Content, Index, Pattern, Line)
          and then (for all N in 1 .. Tui.Text.Line_Count (Index) =>
                      (if Eligible (N, From, Forward, Skip)
                         and then (if Forward then N < Line else N > Line)
                       then
                         not Tui.Pager.Search.Line_Matches
                               (Content, Index, Pattern, N)))
          and then V
                   = (V'Old
                      with delta
                        Top =>
                          Natural'Min
                            (Line,
                             Max_Top
                               (Tui.Text.Line_Count (Index), V.Height'Old)))
        else
          Line = 0
          and then V = V'Old
          and then (for all N in 1 .. Tui.Text.Line_Count (Index) =>
                      (if Eligible (N, From, Forward, Skip)
                       then
                         not Tui.Pager.Search.Line_Matches
                               (Content, Index, Pattern, N))));

   type Markers is array (Tui.Text.Line_Number range <>) of Boolean;
   function Jump
     (Marks : Markers; From : Tui.Text.Line_Number; Forward : Boolean)
      return Natural
   with
     Pre  =>
       Marks'First = 1
       and then Marks'Last >= 0
       and then From <= Natural'Max (1, Marks'Last),
     Post =>
       (if Jump'Result > 0
        then
          Jump'Result in Marks'Range
          and then Marks (Jump'Result)
          and then (if Forward
                    then
                      Jump'Result > From
                      and then (for all I in From + 1 .. Jump'Result - 1 =>
                                  not Marks (I))
                    else
                      Jump'Result < From
                      and then (for all I in Jump'Result + 1 .. From - 1 =>
                                  not Marks (I)))
        else
          (if Forward
           then (for all I in From + 1 .. Marks'Last => not Marks (I))
           else (for all I in 1 .. From - 1 => not Marks (I))));
end Review_Navigation;
