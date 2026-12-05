with BWT_Induced.Positions;

package body BWT_Induced.Restoration
  with SPARK_Mode
is
   procedure Unique_Names
     (Text : Symbols; Rows : BWT.Table; SA, Names : Numbers; M : Natural)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Key_LE);
   begin
      for I in 1 .. M loop
         for J in I .. M loop
            Model.Order_Laws
              (Text, Rows (SA (I)), Rows (SA (J)), 2 * Text'Length);
            pragma
              Assert
                (if I < J
                   then
                     not Model.LE
                           (Text,
                            Rows (SA (J)),
                            Rows (SA (I)),
                            2 * Text'Length));
            pragma
              Loop_Invariant
                (for all K in I .. J =>
                   Model.Key_LE (Text, Rows (SA (I)), Rows (SA (K))));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. I =>
                (for all K in H .. M =>
                   Model.Key_LE (Text, Rows (SA (H)), Rows (SA (K)))));
      end loop;
   end Unique_Names;

   procedure Lift
     (Text : Symbols; Ends, D, E, Pos, Names : Numbers; SA : in out Numbers)
   is
      Order         : constant Numbers := SA (1 .. D'Length)
      with Ghost;
      Reduced_Rows  : constant BWT.Table := Factors.Rows_Of (E)
      with Ghost;
      Original_Rows : constant BWT.Table := Factors.Rows_Of (Ends)
      with Ghost;
      M             : constant Natural := D'Length;
      Inv           : constant Numbers := Positions.Inverse (Order)
      with Ghost;
      procedure Ordered_Pos (A, B : Positive)
      with
        Ghost,
        Pre                =>
          A in Pos'Range
          and then B in A .. Pos'Last
          and then Pos'First = 1
          and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I)),
        Post               => (if A < B then Pos (A) < Pos (B)),
        Subprogram_Variant => (Decreases => B);
      procedure Ordered_Pos (A, B : Positive) is
      begin
         if A < B then
            Ordered_Pos (A, B - 1);
         end if;
      end Ordered_Pos;
      procedure Complete with Ghost is
      begin
         for P in Names'Range loop
            if Names (P) > 0 then
               declare
                  J : constant Positive := Packing.Count (Names, P);
               begin
                  pragma Assert (SA (Inv (J)) = P);
               end;
            end if;
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if Names (Q) > 0
                    then (for some I in 1 .. M => SA (I) = Q)));
         end loop;
         for I in 1 .. M loop
            for J in 1 .. M loop
               if Order (I) < Order (J) then
                  Ordered_Pos (Order (I), Order (J));
               elsif Order (I) > Order (J) then
                  Ordered_Pos (Order (J), Order (I));
               end if;
               pragma
                 Loop_Invariant
                   (for all K in 1 .. J => (if I /= K then SA (I) /= SA (K)));
            end loop;
            pragma
              Loop_Invariant
                (for all H in 1 .. I =>
                   (for all K in 1 .. M => (if H /= K then SA (H) /= SA (K))));
         end loop;
         for I in 1 .. M loop
            for J in I .. M loop
               pragma
                 Assert
                   (Number_Cycles.Key_LE
                      (D, Reduced_Rows (Order (I)), Reduced_Rows (Order (J))));
               pragma
                 Assert
                   (Model.Key_LE
                      (Text,
                       Original_Rows (Pos (Order (I))),
                       Original_Rows (Pos (Order (J)))));
               pragma
                 Loop_Invariant
                   (for all K in I .. J =>
                      Model.Key_LE
                        (Text,
                         Original_Rows (SA (I)),
                         Original_Rows (SA (K))));
            end loop;
            pragma
              Loop_Invariant
                (for all H in 1 .. I =>
                   (for all K in H .. M =>
                      Model.Key_LE
                        (Text,
                         Original_Rows (SA (H)),
                         Original_Rows (SA (K)))));
         end loop;
      end Complete;
   begin
      for I in 1 .. M loop
         SA (I) := Pos (SA (I));
         pragma Loop_Invariant (for all J in I + 1 .. M => SA (J) = Order (J));
         pragma
           Loop_Invariant (for all J in 1 .. I => SA (J) = Pos (Order (J)));
      end loop;
      Complete;
   end Lift;
   procedure Symbol_Order
     (Text : Symbols; Rows : BWT.Table; SA : Numbers; M : Natural)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Key_LE);
   begin
      for I in 1 .. M loop
         for J in I .. M loop
            Model.Prefix_Order
              (Text, Rows (SA (I)), Rows (SA (J)), 1, 2 * Text'Length);
            Model.Letter_Zero (Text, Rows (SA (I)));
            Model.Letter_Zero (Text, Rows (SA (J)));
            pragma
              Assert
                (Model.Letter (Text, Rows (SA (I)), 0)
                   <= Model.Letter (Text, Rows (SA (J)), 0));
            pragma
              Loop_Invariant
                (for all K in I .. J => Text (SA (I)) <= Text (SA (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. I =>
                (for all K in H .. M => Text (SA (H)) <= Text (SA (K))));
      end loop;
   end Symbol_Order;
end BWT_Induced.Restoration;
