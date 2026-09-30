--  The header line of one entry of `git blame --line-porcelain`: the commit
--  that last touched the line, the line's number in that commit's version
--  of the file, and its number in the file being blamed. A fourth field,
--  the size of the group the line starts, may follow; it carries nothing a
--  line-by-line reader needs.

package Git_Changes.Core.Blame
  with SPARK_Mode
is

   procedure Parse_Header
     (Line     : String;
      Id_Last  : out Natural;
      Original : out Natural;
      Final    : out Natural;
      Valid    : out Boolean)
   with
     Post =>
       (if Valid
        then
          Id_Last in Line'Range
          and then Id_Last - Line'First + 1 in 40 | 64
          and then Original >= 1
          and then Final >= 1);

end Git_Changes.Core.Blame;
