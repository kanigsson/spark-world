package body BWT_Induced.Suffixes.Fast.Queue_Order
  with SPARK_Mode
is
   function Build
     (Text : Numbers; First : Positive; Phase : D.Phase; Rows : Positions)
      return S.Insertions
   is
      A : S.Insertions (Rows'Range) := [others => (1, True, 0)];
      procedure To_Record (X, Y : S.Insertion)
      with
        Pre  =>
          X.Letter <= Y.Letter
          and then (if X.Letter = Y.Letter
                    then
                      (if X.Forward = Y.Forward
                       then X.Source < Y.Source
                       else X.Forward)),
        Post => S.In_Order (X, Y)
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", S.In_Order);
      begin
         null;
      end To_Record;
   begin
      for R in Rows'Range loop
         A (R) :=
           (Text (Rows (R)),
            F.L_Type (Text, Rows (R)),
            D.Source (Text, First, Rows (R), Phase));
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                A (J).Letter = Text (Rows (J))
                and then A (J).Forward = F.L_Type (Text, Rows (J))
                and then A (J).Source = D.Source (Text, First, Rows (J), Phase)
                and then A (J).Source <= BWT.Max_Length);
      end loop;
      for R in Rows'Range loop
         for J in R + 1 .. Rows'Last loop
            D.Record_Order (Text, First, Rows (R), Rows (J), Phase);
            To_Record (A (R), A (J));
            pragma
              Loop_Invariant
                (for all H in R + 1 .. J => S.In_Order (A (R), A (H)));
         end loop;
         pragma
           Loop_Invariant
             (for all K in 1 .. R =>
                (for all H in K + 1 .. Rows'Last =>
                   S.In_Order (A (K), A (H))));
      end loop;
      pragma Assert (S.Ordered (A));
      return A;
   end Build;

   procedure Bounds
     (Text  : Numbers;
      First : Positive;
      Phase : D.Phase;
      Rows  : Positions;
      A     : S.Insertions;
      C     : Positive)
   is
      Kind : constant F.Queue_Kind :=
        (case Phase is
           when I.Forward   => F.Left,
           when I.Backward  => F.Right,
           when I.Landmarks => F.Seeds_Only);
      Lo   : constant Natural := D.Remaining (Text, First, 1, C - 1, Phase);
      Hi   : constant Natural := D.Remaining (Text, First, 1, C, Phase);
   begin
      F.Population_Order (Text, First + 1, C - 1, C, Kind);
      F.Population_Order (Text, First + 1, C, Natural'Last, Kind);
      for R in Rows'Range loop
         D.Bucket (Text, First, Rows (R), Phase);
         if A (R).Letter < C then
            F.Population_Order (Text, First + 1, A (R).Letter, C - 1, Kind);
         elsif A (R).Letter > C then
            F.Population_Order (Text, First + 1, C, A (R).Letter - 1, Kind);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                ((J in Lo + 1 .. Hi) = (A (J).Letter = C)));
      end loop;
   end Bounds;

   procedure Produced
     (Text    : Numbers;
      First   : Positive;
      Feed    : Positions;
      Forward : Boolean;
      Time    : Natural)
   is
      P : constant Positive := Emit (Text, First, Feed, Forward, Time);
   begin
      if Time > 0 then
         pragma Assert (I.Eligible (Text, First, P + 1, Stream_For (Forward)));
         pragma
           Assert (D.Row (Text, First, P + 1, Stream_For (Forward)) = Time);
      end if;
   end Produced;

   procedure Unique_Write
     (Text       : Numbers;
      First      : Positive;
      Phase      : D.Phase;
      Rows, Feed : Positions;
      A          : S.Insertions;
      Forward    : Boolean;
      Time       : Natural)
   is
      P      : constant Positive := Emit (Text, First, Feed, Forward, Time);
      Active : constant Boolean := Destination (Text, P, Forward) = Phase;
   begin
      Produced (Text, First, Feed, Forward, Time);
      for R in A'Range loop
         declare
            Q : constant Positive := Rows (R);
         begin
            if A (R).Forward = Forward and then A (R).Source = Time then
               D.Direction (Text, First, Q, Phase);
               if Q < Text'Last then
                  pragma
                    Assert
                      (I.Eligible (Text, First, Q + 1, Stream_For (Forward)));
                  pragma
                    Assert
                      (D.Row (Text, First, Q + 1, Stream_For (Forward)) = Time
                         and then Feed (Time) = Q + 1);
               end if;
               pragma Assert (Q = P and then Active);
            elsif Active and then D.Row (Text, First, P, Phase) = R then
               pragma Assert (Rows (R) = P);
            end if;
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                ((A (J).Forward = Forward and then A (J).Source = Time)
                 = (Active and then D.Row (Text, First, P, Phase) = J)));
      end loop;
   end Unique_Write;
end BWT_Induced.Suffixes.Fast.Queue_Order;
