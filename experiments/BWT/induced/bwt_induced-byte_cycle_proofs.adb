package body BWT_Induced.Byte_Cycle_Proofs
  with SPARK_Mode
is
   use type BWT.Table;

   procedure Compare (S : String; A, B : BWT.Rotation; Size : Natural) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", BWT.Letter);
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Byte_Cycles.Letter);
   begin
      if Size > 0 then
         Compare (S, A, B, Size - 1);
      end if;
   end Compare;

   procedure Key_Model (S : String; A, B : BWT.Rotation) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", BWT.Key_LE);
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Byte_Cycles.Key_LE);
   begin
      Compare (S, A, B, 2 * S'Length);
   end Key_Model;

   procedure Factor_Model (S : String; Ends : Numbers) is
      R : constant BWT.Table := Factors.Rows_Of (Ends);
      F : constant BWT.Table := BWT.Bijective.Factor_Rotations (S);
   begin
      pragma Assert (Factors.Layout (F, S'Length));
      Factors.Unique (Ends, R, F);
      for P in R'Range loop
         if R (P).Offset > 0 then
            Compare (S, R (P), (R (P).First, R (P).Length, 0), 2 * S'Length);
         end if;
         pragma
           Loop_Invariant
             (for all Q in R'First .. P =>
                (if R (Q).Offset > 0
                 then
                   not Byte_Cycles.LE
                         (S,
                          R (Q),
                          (R (Q).First, R (Q).Length, 0),
                          2 * S'Length)));
      end loop;
      for P in 2 .. R'Last loop
         if R (P).Offset = 0 then
            Compare
              (S, R (P), (R (P - 1).First, R (P - 1).Length, 0), 2 * S'Length);
         end if;
         pragma
           Loop_Invariant
             (for all Q in 2 .. P =>
                (if R (Q).Offset = 0
                 then
                   Byte_Cycles.LE
                     (S,
                      R (Q),
                      (R (Q - 1).First, R (Q - 1).Length, 0),
                      2 * S'Length)));
      end loop;
   end Factor_Model;

   procedure Translate_Order (S : String; Rows : BWT.Table; SA : Numbers)
   with
     Pre  => BWT.Supported (S) and then Byte_Cycles.Ordered (S, Rows, SA),
     Post =>
       (for all I in SA'Range =>
          (for all J in I .. SA'Last =>
             BWT.Key_LE (S, Rows (SA (I)), Rows (SA (J)), BWT.Later_First)));

   procedure Translate_Order (S : String; Rows : BWT.Table; SA : Numbers) is
   begin
      for I in SA'Range loop
         for J in I .. SA'Last loop
            Key_Model (S, Rows (SA (I)), Rows (SA (J)));
            pragma
              Loop_Invariant
                (for all K in I .. J =>
                   BWT.Key_LE
                     (S, Rows (SA (I)), Rows (SA (K)), BWT.Later_First));
         end loop;
         pragma
           Loop_Invariant
             (for all J in SA'First .. I =>
                (for all K in J .. SA'Last =>
                   BWT.Key_LE
                     (S, Rows (SA (J)), Rows (SA (K)), BWT.Later_First)));
      end loop;
   end Translate_Order;

   procedure Order_Model (S : String; Ends, SA : Numbers) is
      R : constant BWT.Table := Factors.Rows_Of (Ends);
      F : constant BWT.Table := BWT.Bijective.Factor_Rotations (S);
   begin
      pragma Assert (Factors.Layout (F, S'Length));
      Factors.Unique (Ends, R, F);
      Translate_Order (S, R, SA);
   end Order_Model;
end BWT_Induced.Byte_Cycle_Proofs;
