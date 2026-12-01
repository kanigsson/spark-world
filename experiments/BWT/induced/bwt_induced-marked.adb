with BWT_Induced.Positions;

package body BWT_Induced.Marked
  with SPARK_Mode
is
   procedure Single_Factor (Text : Numbers; Rows : BWT.Table) is
      use type BWT.Rotation;
   begin
      pragma Assert (Rows (1) = (1, Text'Length, 0));
      Number_Cycles.Letter_Zero (Text, Rows (1));
      for P in Rows'Range loop
         pragma Assert (Rows (P) = (1, Text'Length, P - 1));
         Number_Cycles.Letter_Zero (Text, Rows (P));
         pragma
           Assert
             (if P > 1
                then
                  not Number_Cycles.LE
                        (Text, Rows (P), Rows (1), 2 * Text'Length));
         pragma
           Loop_Invariant
             (for all Q in 1 .. P =>
                Rows (Q) = (1, Text'Length, Q - 1)
                and then (if Q > 1
                          then
                            not Number_Cycles.LE
                                  (Text,
                                   Rows (Q),
                                   Rows (1),
                                   2 * Text'Length)));
      end loop;
   end Single_Factor;
   procedure Marker_First (Text : Numbers; Rows : BWT.Table; SA : Numbers) is
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Number_Cycles.Key_LE);
      Inv : constant Numbers := Positions.Inverse (SA);
   begin
      pragma Assert (SA (Inv (1)) = 1);
      pragma Assert (Number_Cycles.Key_LE (Text, Rows (SA (1)), Rows (1)));
      Number_Cycles.Letter_Zero (Text, Rows (1));
      Number_Cycles.Letter_Zero (Text, Rows (SA (1)));
      pragma Assert (Number_Cycles.LE (Text, Rows (SA (1)), Rows (1), 2 * Text'Length));
      Number_Cycles.Prefix_Order (Text, Rows (SA (1)), Rows (1), 1, 2 * Text'Length);
      pragma Assert (Text (SA (1)) <= Text (1));
   end Marker_First;
end BWT_Induced.Marked;
