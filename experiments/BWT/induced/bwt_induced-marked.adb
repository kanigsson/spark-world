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
      pragma
        Assert
          (Number_Cycles.LE (Text, Rows (SA (1)), Rows (1), 2 * Text'Length));
      Number_Cycles.Prefix_Order
        (Text, Rows (SA (1)), Rows (1), 1, 2 * Text'Length);
      pragma Assert (Text (SA (1)) <= Text (1));
   end Marker_First;
   --  The first wrapped symbol is the marker. Thus every comparison
   --  through the end of the shorter suffix agrees with finite order.
   procedure Translate (Text : Numbers; Rows : BWT.Table; A, B : Positive)
   with
     Pre  =>
       Marked_Text (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Rows (1).Length = Text'Length
       and then A in Text'Range
       and then B in Text'Range
       and then Number_Cycles.Key_LE (Text, Rows (A), Rows (B)),
     Post => Finite_LE (Text, A, B)
   is
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Number_Cycles.Key_LE);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Finite_LE);
      procedure Read_Letter (P : Positive; K : Natural)
      with
        Pre  =>
          Marked_Text (Text)
          and then Factors.Layout (Rows, Text'Length)
          and then Rows (1).Length = Text'Length
          and then P in Text'Range
          and then K <= Text'Last - P + 1,
        Post =>
          Number_Cycles.Letter (Text, Rows (P), K) = End_Key (Text, P + K)
      is
         pragma
           Annotate
             (GNATprove,
              Unhide_Info,
              "Expression_Function_Body",
              Number_Cycles.Letter);
      begin
         pragma Assert (Rows (1).Length = Text'Length);
         pragma Assert (Rows (P).First = 1 and then Rows (P).Offset = P - 1);
      end Read_Letter;
      procedure Prefix (K : Natural)
      with
        Pre                =>
          Marked_Text (Text)
          and then Factors.Layout (Rows, Text'Length)
          and then Rows (1).Length = Text'Length
          and then A in Text'Range
          and then B in Text'Range
          and then K <= Text'Last - Positive'Max (A, B) + 1
          and then Finite_Common (Text, A, B, K),
        Post               =>
          Number_Cycles.Equal_Prefix (Text, Rows (A), Rows (B), K),
        Subprogram_Variant => (Decreases => K)
      is
      begin
         if K > 0 then
            Prefix (K - 1);
            Read_Letter (A, K - 1);
            Read_Letter (B, K - 1);
         end if;
      end Prefix;
   begin
      pragma
        Assert (Number_Cycles.LE (Text, Rows (A), Rows (B), 2 * Text'Length));
      for K in 0 .. Text'Last - Positive'Max (A, B) + 1 loop
         if Finite_Common (Text, A, B, K) then
            Prefix (K);
            Number_Cycles.Prefix_Order
              (Text, Rows (A), Rows (B), K + 1, 2 * Text'Length);
            Read_Letter (A, K);
            Read_Letter (B, K);
            pragma Assert (End_Key (Text, A + K) <= End_Key (Text, B + K));
         end if;
         pragma
           Loop_Invariant
             (for all H in 0 .. K =>
                (if Finite_Common (Text, A, B, H)
                 then End_Key (Text, A + H) <= End_Key (Text, B + H)));
      end loop;
   end Translate;
   procedure Finite_Order (Text : Numbers; Rows : BWT.Table; SA : Numbers) is
   begin
      for I in 2 .. SA'Last loop
         for J in I + 1 .. SA'Last loop
            Translate (Text, Rows, SA (I), SA (J));
            pragma
              Loop_Invariant
                (for all K in I + 1 .. J => Finite_LE (Text, SA (I), SA (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all R in 2 .. I =>
                (for all J in R + 1 .. SA'Last =>
                   Finite_LE (Text, SA (R), SA (J))));
      end loop;
   end Finite_Order;
end BWT_Induced.Marked;
