package body Tui.Surface.Diff
  with SPARK_Mode => On
is

   -------------
   -- Compute --
   -------------

   procedure Compute
     (Previous, Current : Surface;
      Changes           : out Change_Array;
      Count             : out Natural)
   is
      N : Natural := 0;  --  number of changes recorded so far
   begin
      --  Fully initialise the out parameter so flow analysis is happy; the
      --  postcondition only constrains the 1 .. Count prefix.
      Changes := (others => (Row => 1, Column => 1, Value => Blank_Cell));

      for R in Row_Index range 1 .. Current.Rows loop

         for C in Col_Index range 1 .. Current.Cols loop

            if Get (Previous, R, C) /= Get (Current, R, C) then
               N := N + 1;
               Changes (N) :=
                 (Row => R, Column => C, Value => Get (Current, R, C));
            end if;

            pragma
              Loop_Invariant
                (N
                   <= (Natural (R) - 1)
                      * Natural (Current.Cols)
                      + Natural (C));
            pragma Loop_Invariant (N <= Changes'Length);
            pragma Loop_Invariant (Ordered (Changes, N));
            pragma
              Loop_Invariant
                (for all I in 1 .. N =>
                   In_Bounds (Current, Changes (I).Row, Changes (I).Column)
                   and then (Changes (I).Row < R
                             or else (Changes (I).Row = R
                                      and then Changes (I).Column <= C))
                   and then Changes (I).Value
                            = Get
                                (Current, Changes (I).Row, Changes (I).Column)
                   and then Get (Previous, Changes (I).Row, Changes (I).Column)
                            /= Get
                                 (Current,
                                  Changes (I).Row,
                                  Changes (I).Column));
            pragma
              Loop_Invariant
                (for all RR in Row_Index range 1 .. R =>
                   (for all CC in Col_Index range 1 .. Current.Cols =>
                      (if (RR < R or else CC <= C)
                         and then Get (Previous, RR, CC)
                                  /= Get (Current, RR, CC)
                       then
                         (for some I in 1 .. N =>
                            Changes (I).Row = RR
                            and then Changes (I).Column = CC))));
         end loop;
         pragma Loop_Invariant (N <= Natural (R) * Natural (Current.Cols));
         pragma Loop_Invariant (N <= Changes'Length);
         pragma Loop_Invariant (Ordered (Changes, N));
         pragma
           Loop_Invariant
             (for all I in 1 .. N =>
                In_Bounds (Current, Changes (I).Row, Changes (I).Column)
                and then Changes (I).Row <= R
                and then Changes (I).Value
                         = Get (Current, Changes (I).Row, Changes (I).Column)
                and then Get (Previous, Changes (I).Row, Changes (I).Column)
                         /= Get
                              (Current, Changes (I).Row, Changes (I).Column));
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. R =>
                (for all CC in Col_Index range 1 .. Current.Cols =>
                   (if Get (Previous, RR, CC) /= Get (Current, RR, CC)
                    then
                      (for some I in 1 .. N =>
                         Changes (I).Row = RR
                         and then Changes (I).Column = CC))));
      end loop;
      Count := N;
   end Compute;
end Tui.Surface.Diff;
