package body Screen
  with SPARK_Mode
is
   procedure Paint
     (Frame  : in out Surface;
      D      : Document;
      L      : Maps;
      Colors : Palette_Map;
      V      : Display;
      View   : in out Window;
      Name   : Wide_Wide_String)
   is
      Rows : constant Extent := Natural (Frame.Rows);
      Cols : constant Extent := Natural (Frame.Cols);
   begin
      View :=
        Follow
          (View,
           L.Visual (D.S.Head),
           L.Visual (D.N + 1).Line,
           Rows,
           Cols - Margin (L.Logical (D.N + 1).Line, Cols, V.C.Settings),
           V.C.Settings.Wrap);
      declare
         Title  : constant Wide_Wide_String :=
           Header (V, L.Logical (D.S.Head), Name);
         Status : constant Wide_Wide_String := Footer (V);
         function At_Cell (R : Row_Index; J : Col_Index) return Cell
         is (Pixel
               (D,
                L,
                Colors,
                V,
                View,
                Rows,
                Cols,
                Natural (R),
                Natural (J),
                Title,
                Status))
         with
           Pre =>
             L.Visual (1) = (1, 0)
             and Title'Last < Integer'Last
             and Status'Last < Integer'Last;
      begin
         for R in 1 .. Frame.Rows loop
            for J in 1 .. Frame.Cols loop
               Set (Frame, R, J, At_Cell (R, J));
               pragma
                 Loop_Invariant
                   (Static =>
                      (for all Y in 1 .. R - 1 =>
                         (for all X in 1 .. Frame.Cols =>
                            Get (Frame, Y, X) = At_Cell (Y, X))));
               pragma
                 Loop_Invariant
                   (Static =>
                      (for all X in 1 .. J =>
                         Get (Frame, R, X) = At_Cell (R, X)));
            end loop;
            pragma
              Loop_Invariant
                (Static =>
                   (for all Y in 1 .. R =>
                      (for all X in 1 .. Frame.Cols =>
                         Get (Frame, Y, X) = At_Cell (Y, X))));
         end loop;
      end;
   end Paint;
end Screen;
