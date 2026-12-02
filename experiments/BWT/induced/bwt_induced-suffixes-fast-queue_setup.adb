package body BWT_Induced.Suffixes.Fast.Queue_Setup
  with SPARK_Mode
is
   procedure Extent (Text : Numbers; First, K : Positive; W : M.Witness) is
   begin
      F.Queue_Totals (Text, First + 1, K);
      F.Population_Order (Text, First + 1, K, Natural'Last, F.Left);
      F.Population_Order (Text, First + 1, K, Natural'Last, F.Right);
   end Extent;

   procedure Initial_Places
     (Text : Numbers; Pos : Slots; W : M.Witness; SA : Slots) is
   begin
      for R in 1 .. W.Left loop
         if not W.L.A (R).Forward then
            declare
               P : constant Positive := W.L.Rows (R);
               J : constant Integer := Pos'Last - F.Seeds (Text, P + 1);
            begin
               pragma Assert (not F.L_Type (Text, P) and then P > Pos (1));
               pragma Assert (F.Seed (Text, P));
               pragma
                 Assert (J in Pos'Range and then Pos (J) = P and then J > 1);
               D.Seed_Position (Text, Pos (1), P);
               pragma
                 Assert (R = F.Seed_Cursor (Text, Pos (1), P + 1, Text (P)));
            end;
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if not W.L.A (J).Forward
                 then SA (J)'Initialized and then SA (J) = W.L.Rows (J)));
      end loop;
   end Initial_Places;

   procedure Flag_Before
     (Text  : Numbers;
      First : Positive;
      W     : M.Witness;
      SA    : Slots;
      C     : Positive) is
   begin
      B.Seed_Marks (Text, First, W, C);
   end Flag_Before;

   procedure Flag_After
     (Text       : Numbers;
      First      : Positive;
      W          : M.Witness;
      Before, SA : Slots;
      C          : Positive) is
   begin
      B.Seed_Marks (Text, First, W, C);
      for R in 1 .. W.Left loop
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if not W.L.A (J).Forward
                 then
                   SA (J)'Initialized
                   and then SA (J)
                            = (if W.L.A (J).Letter <= C
                               then W.L.Starts (J)
                               else W.L.Rows (J))));
      end loop;
   end Flag_After;

   procedure Initial_Tables
     (Text     : Numbers;
      First    : Positive;
      W        : M.Witness;
      X, Stamp : Channel_Values;
      Forward  : Boolean;
      K        : Positive)
   is
      T : constant Natural := (if Forward then 0 else W.Right);
   begin
      for C in X'Range (1) loop
         for Side in Boolean loop
            declare
               P : constant D.Phase := M.Channel (Forward, Side);
            begin
               B.Initialize_Channel (Text, First, W, P, Forward, C + 1);
               pragma
                 Assert
                   (X (C, Side)
                      = M.Cursor
                          (Text,
                           First,
                           M.Pick (W, P),
                           P,
                           Forward,
                           T,
                           M.Offset (W, P),
                           C + 1));
            end;
            pragma
              Loop_Invariant
                (for all Y in False .. Side =>
                   (declare
                      P : constant D.Phase := M.Channel (Forward, Y);
                    begin
                      X (C, Y)
                      = M.Cursor
                          (Text,
                           First,
                           M.Pick (W, P),
                           P,
                           Forward,
                           T,
                           M.Offset (W, P),
                           C + 1)
                      and then Stamp (C, Y)
                               = M.Marks.Previous
                                   (Text,
                                    M.Pick (W, M.Q.Stream_For (Forward)).Rows,
                                    M.Pick (W, P).A,
                                    C + 1,
                                    Forward,
                                    T)));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 0 .. C =>
                (for all Side in Boolean =>
                   (declare
                      P : constant D.Phase := M.Channel (Forward, Side);
                    begin
                      X (H, Side)
                      = M.Cursor
                          (Text,
                           First,
                           M.Pick (W, P),
                           P,
                           Forward,
                           T,
                           M.Offset (W, P),
                           H + 1)
                      and then Stamp (H, Side)
                               = M.Marks.Previous
                                   (Text,
                                    M.Pick (W, M.Q.Stream_For (Forward)).Rows,
                                    M.Pick (W, P).A,
                                    H + 1,
                                    Forward,
                                    T))));
      end loop;
   end Initial_Tables;

   procedure Start
     (Text : Numbers; First, K : Positive; W : M.Witness; SA : Slots) is
   begin
      null;
   end Start;

   procedure Completed_Heads
     (Text         : Numbers;
      First        : Positive;
      W            : M.Witness;
      Write, Stamp : Channel_Values)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", M.Cursor);
   begin
      for C in Write'Range (1) loop
         pragma
           Assert
             (Write (C, False)
                = M.Cursor
                    (Text,
                     First,
                     M.Pick (W, M.Channel (True, False)),
                     M.Channel (True, False),
                     True,
                     W.Left + 1,
                     M.Offset (W, M.Channel (True, False)),
                     C + 1));
         pragma
           Loop_Invariant
             (for all K in 0 .. C =>
                Write (K, False)
                = M.Cursor
                    (Text,
                     First,
                     W.R,
                     I.Backward,
                     True,
                     W.Left + 1,
                     M.Offset (W, I.Backward),
                     K + 1));
      end loop;
   end Completed_Heads;

   procedure Empty_Clocks (Text : Numbers; First : Positive; W : M.Witness) is
   begin
      null;
   end Empty_Clocks;

   procedure Before_Reverse
     (Text : Numbers; First : Positive; W : M.Witness; SA : Slots) is
   begin
      for R in 1 .. W.Right loop
         if W.R.A (R).Forward and then W.R.Rows (R) < Text'Last then
            D.Direction (Text, First, W.R.Rows (R), I.Backward);
            pragma Assert (W.R.A (R).Source <= W.Left);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if W.R.A (J).Forward then W.R.A (J).Source <= W.Left));
      end loop;
   end Before_Reverse;

   procedure Before_Flip
     (Text  : Numbers;
      First : Positive;
      W     : M.Witness;
      SA    : Slots;
      C     : Positive)
   is
      Base : constant Natural := M.Offset (W, I.Backward);
      Lo   : constant Integer := Flip_Low (Text, First, W, C);
      Hi   : constant Integer := Flip_High (Text, First, W, C);
   begin
      B.Ranges (Text, First, W, I.Backward, C);
      for R in Lo .. Hi loop
         pragma
           Assert
             (W.R.A (R - Base).Forward and then W.R.A (R - Base).Letter = C);
         pragma
           Assert (SA (R)'Initialized and then SA (R) = W.R.Starts (R - Base));
         pragma
           Loop_Invariant
             (for all J in Lo .. R =>
                SA (J)'Initialized
                and then SA (J) /= 0
                and then SA (J) in 1 - BWT.Max_Length .. BWT.Max_Length - 1);
      end loop;
   end Before_Flip;

   procedure After_Flip
     (Text       : Numbers;
      First      : Positive;
      W          : M.Witness;
      Before, SA : Slots;
      C          : Positive)
   is
      Base : constant Natural := M.Offset (W, I.Backward);
   begin
      B.Ranges (Text, First, W, I.Backward, C);
      B.Last_L (Text, First, W, C);
      for R in 1 .. W.Right loop
         if W.R.A (R).Forward and then W.R.A (R).Letter = C then
            pragma
              Assert
                (Before (Base + R)'Initialized
                   and then Before (Base + R) = W.R.Starts (R));
            pragma Assert (abs SA (Base + R) = W.R.Rows (R));
            pragma Assert ((SA (Base + R) < 0) = (W.R.Ends (R) < 0));
            pragma
              Assert
                (abs W.R.Ends (R) = W.R.Rows (R)
                   and then SA (Base + R) = W.R.Ends (R));
         elsif W.R.A (R).Forward then
            pragma
              Assert
                (Base + R
                 not in Flip_Low (Text, First, W, C)
                      .. Flip_High (Text, First, W, C));
            pragma
              Assert
                (Before (Base + R)'Initialized
                   and then SA (Base + R)'Initialized
                   and then SA (Base + R) = Before (Base + R));
            pragma
              Assert
                (SA (Base + R)
                   = (if W.R.A (R).Letter <= C
                      then W.R.Ends (R)
                      else W.R.Starts (R)));
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if W.R.A (J).Forward
                 then
                   SA (Base + J)'Initialized
                   and then SA (Base + J)
                            = (if W.R.A (J).Letter <= C
                               then W.R.Ends (J)
                               else W.R.Starts (J))));
      end loop;
   end After_Flip;

   procedure Start_Reverse
     (Text : Numbers; First, K : Positive; W : M.Witness; SA : Slots)
   is
      procedure Sources (Phase : D.Phase; V : M.Segment)
      with
        Pre  =>
          M.Valid (Text, First, W)
          and then Phase /= I.Forward
          and then M.Represents (Text, First, Phase, V),
        Post =>
          (for all R in 1 .. V.N =>
             (if not V.A (R).Forward then V.A (R).Source <= W.Right));
      procedure Sources (Phase : D.Phase; V : M.Segment) is
      begin
         for R in 1 .. V.N loop
            if not V.A (R).Forward then
               D.Direction (Text, First, V.Rows (R), Phase);
               pragma Assert (V.A (R).Source <= W.Right);
            end if;
            pragma
              Loop_Invariant
                (for all J in 1 .. R =>
                   (if not V.A (J).Forward then V.A (J).Source <= W.Right));
         end loop;
      end Sources;
   begin
      Sources (I.Backward, W.R);
      Sources (I.Landmarks, W.Seeds);
   end Start_Reverse;

   procedure Named (Text : Numbers; Pos : Slots; W : M.Witness; SA : Slots) is
   begin
      for R in 1 .. W.M loop
         declare
            P : constant Positive := W.Seeds.Rows (R);
         begin
            D.Direction (Text, Pos (1), P, I.Landmarks);
            pragma
              Assert
                (not W.Seeds.A (R).Forward
                   and then W.Seeds.A (R).Source in 1 .. W.Right);
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                SA (J)'Initialized and then SA (J) = W.Seeds.Ends (J));
      end loop;
   end Named;
end BWT_Induced.Suffixes.Fast.Queue_Setup;
