with Text_Diffs;

package Review_Assembly.Diffs
  with SPARK_Mode, Always_Terminates
is
   --  From the byte path produced by Compare to every row of a text file.
   --  Visible and H are workspace and witnesses for the selected hunks.
   procedure Build
     (Info          : File_Info;
      Old, New_Text : String;
      A, B          : Text_Lines.Boundaries;
      S             : Script;
      Context       : Natural;
      Visible       : out Mask;
      H             : out Hunks;
      Last          : out Natural;
      Result        : in out Block)
   with
     Pre  =>
       Fits (Info)
       and then Info.Kind = Text_Change
       and then Old'Length <= Review_Text.Max_Input
       and then New_Text'Length <= Review_Text.Max_Input
       and then S'Last = S'Length
       and then Text_Diffs.Byte_Path (Old, New_Text, A, B, S)
       and then Visible'First = 1
       and then Visible'Last = S'Length
       and then H'First = 1
       and then H'Last = S'Length
       and then Result.Items = null,
     Post =>
       Valid_Input (Old, New_Text, A, B, S)
       and then (for all I in S'Range =>
                   Visible (I) = Selected (S, I, Context))
       and then Last <= H'Length
       and then Covers (Visible, H (1 .. Last))
       and then Ordered (S, H (1 .. Last))
       and then Result.Items /= null
       and then Result.Items'First = 1
       and then Result.Last <= Result.Items'Length
       and then Same
                  (Result.Items (1 .. Result.Last),
                   File_Model
                     (Info, Old, New_Text, A, B, S, H (1 .. Last), Last));
end Review_Assembly.Diffs;
