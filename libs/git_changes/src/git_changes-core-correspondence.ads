--  Where a line of one side of a file comparison lies on the other side.
--
--  A comparison of one file is a list of changed regions, each a run of
--  lines on the old side replaced by a run on the new side. A line outside
--  every region is unchanged: it has exactly one counterpart, shifted by
--  what the regions before it added and removed. A line inside a region has
--  none; it maps into the run that replaced it instead, at the same offset
--  while that run is long enough and to its last line after that, so a
--  position carried across a change lands on the change rather than past it.
--
--  A zero-line run follows Git's convention: it names the line after which
--  the run would be, so an insertion at the top of a file names line 0.
--
--  This is the one primitive that diff rendering, carrying a position from
--  one revision to another, blame and range history all need. A structural
--  matcher would replace the regions, not this interface.

package Git_Changes.Core.Correspondence
  with SPARK_Mode
is

   --  Far beyond any file a capture limit admits, and small enough that the
   --  offsets below never approach Natural'Last.
   Max_Line : constant := 2**28;
   subtype Line_Value is Natural range 0 .. Max_Line;

   type Region is record
      Old_First : Line_Value := 0;
      Old_Count : Line_Value := 0;
      New_First : Line_Value := 0;
      New_Count : Line_Value := 0;
   end record;

   --  In ascending order, as Git reports them. Out-of-order regions cannot
   --  make the mapping fail, only make it imprecise.
   type Region_Array is array (Positive range <>) of Region;

   type Direction is (Old_To_New, New_To_Old);

   type Mapping is record
      Line  : Line_Value := 0;
      --  The line is unchanged, and its counterpart is exact.
      Exact : Boolean := False;
   end record;

   --  Limit is the number of lines on the destination side when the caller
   --  knows it; the result never exceeds it, and is 0 only when it is 0.
   function Map
     (Regions : Region_Array;
      Line    : Positive;
      Way     : Direction;
      Limit   : Line_Value := Max_Line) return Mapping
   with
     Pre  => Line <= Max_Line,
     Post =>
       Map'Result.Line <= Limit
       and then (if Limit > 0 then Map'Result.Line >= 1)
       and then (if Regions'Length = 0 and then Line <= Limit
                 then Map'Result = (Line => Line, Exact => True));

end Git_Changes.Core.Correspondence;
