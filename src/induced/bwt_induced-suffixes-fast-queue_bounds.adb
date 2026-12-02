package body BWT_Induced.Suffixes.Fast.Queue_Bounds
  with SPARK_Mode
is
   procedure Ranges
     (Text  : Numbers;
      First : Positive;
      W     : M.Witness;
      Phase : D.Phase;
      C     : Positive)
   is
      V  : constant M.Segment := M.Pick (W, Phase);
      Lo : constant Natural := D.Remaining (Text, First, 1, C - 1, Phase);
      Hi : constant Natural := D.Remaining (Text, First, 1, C, Phase);
      B  : constant Integer := D.End_L (Text, First, C, Phase);
   begin
      Q.Bounds (Text, First, Phase, V.Rows, V.A, C);
      F.Next_Queue_Bucket (Text, First + 1, C);
      for R in V.Rows'Range loop
         if V.A (R).Letter = C then
            D.Type_Bound (Text, First, V.Rows (R), Phase);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                ((J in Lo + 1 .. B)
                 = (V.A (J).Letter = C and then V.A (J).Forward))
                and then ((J in B + 1 .. Hi)
                          = (V.A (J).Letter = C
                             and then not V.A (J).Forward)));
      end loop;
   end Ranges;

   procedure Initialize_Channel
     (Text    : Numbers;
      First   : Positive;
      W       : M.Witness;
      Phase   : D.Phase;
      Forward : Boolean;
      C       : Positive)
   is
      V : constant M.Segment := M.Pick (W, Phase);
      T : constant Natural := (if Forward then 0 else W.Right);
   begin
      for J in 1 .. V.N loop
         if not Forward and then not V.A (J).Forward then
            declare
               P : constant Positive := V.Rows (J);
            begin
               D.Direction (Text, First, P, Phase);
               pragma
                 Assert
                   (P < Text'Last
                      and then I.Eligible (Text, First, P + 1, I.Backward));
               pragma
                 Assert
                   (V.A (J).Source = D.Row (Text, First, P + 1, I.Backward)
                      and then V.A (J).Source <= W.Right);
            end;
         end if;
         pragma
           Loop_Invariant
             (S.Count (V.A, C, Forward, T, J) = 0
                and then Fast.Stamps.Prior (V.A, C, Forward, T, J) = 0);
      end loop;
   end Initialize_Channel;

   procedure Left_Filled
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
   is
      Lo : constant Natural := D.Remaining (Text, First, 1, C - 1, I.Backward);
      Hi : constant Integer := D.End_L (Text, First, C, I.Backward);
   begin
      Ranges (Text, First, W, I.Backward, C);
      for R in W.R.A'Range loop
         if W.R.A (R).Forward and then W.R.Rows (R) < Text'Last then
            D.Direction (Text, First, W.R.Rows (R), I.Backward);
            pragma
              Assert
                (D.Row (Text, First, W.R.Rows (R) + 1, I.Forward) <= W.Left);
         end if;
         pragma
           Assert
             (S.Seen (W.R.A (R), C, True, W.Left + 1) = (R in Lo + 1 .. Hi));
         pragma
           Loop_Invariant
             (S.Count (W.R.A, C, True, W.Left + 1, R)
                = Integer'Max (0, Integer'Min (R, Hi) - Lo));
      end loop;
   end Left_Filled;

   procedure Seed_Marks
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
   is
      B  : constant Integer := D.End_L (Text, First, C, I.Forward);
      Hi : constant Natural := D.Remaining (Text, First, 1, C, I.Forward);
   begin
      Ranges (Text, First, W, I.Forward, C);
      for R in B + 1 .. Hi loop
         if R > 1 then
            if R = B + 1 then
               pragma
                 Assert
                   (W.L.A (R - 1).Letter /= C or else W.L.A (R - 1).Forward);
            else
               pragma
                 Assert
                   (W.L.A (R - 1).Letter = C
                      and then not W.L.A (R - 1).Forward);
            end if;
         end if;
         pragma
           Assert (M.FC.Start (Text, W.L.Rows, I.Forward, R) = (R = B + 1));
         pragma
           Loop_Invariant
             (for all J in B + 1 .. R =>
                W.L.Starts (J) = M.FC.Mark (W.L.Rows (J), J = B + 1));
      end loop;
   end Seed_Marks;

   procedure Last_L
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
   is
      Lo : constant Natural := D.Remaining (Text, First, 1, C - 1, I.Backward);
      Hi : constant Integer := D.End_L (Text, First, C, I.Backward);
   begin
      Ranges (Text, First, W, I.Backward, C);
      if Lo < Hi and then Hi < W.Right then
         pragma
           Assert
             (W.R.A (Hi + 1).Letter /= C or else not W.R.A (Hi + 1).Forward);
         pragma Assert (M.FC.Last (Text, W.R.Rows, I.Backward, Hi));
      end if;
   end Last_L;
end BWT_Induced.Suffixes.Fast.Queue_Bounds;
