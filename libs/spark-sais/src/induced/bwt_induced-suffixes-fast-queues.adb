package body BWT_Induced.Suffixes.Fast.Queues
  with SPARK_Mode
is
   function Describe
     (Text : Numbers; First : Positive; Phase : D.Phase) return Segment
   is
      Rows   : constant Positions := D.All_Rows (Text, First, Phase);
      A      : constant S.Insertions := Q.Build (Text, First, Phase, Rows);
      Starts : constant Slots :=
        [for R in Rows'Range => FC.Signed (Text, Rows, Phase, True, R)];
      Ends   : constant Slots :=
        [for R in Rows'Range => FC.Signed (Text, Rows, Phase, False, R)];
   begin
      for R in Rows'Range loop
         D.Direction (Text, First, Rows (R), Phase);
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if Phase = I.Forward and then A (J).Forward
                 then A (J).Source < J
                 elsif Phase = I.Backward and then not A (J).Forward
                 then A (J).Source > J));
      end loop;
      return (Rows'Length, Rows, A, Starts, Ends);
   end Describe;

   function Model (Text : Numbers; Pos : Slots) return Witness is
      First : constant Positive := Pos (1);
      L     : constant Segment := Describe (Text, First, I.Forward);
      R     : constant Segment := Describe (Text, First, I.Backward);
      M     : constant Segment := Describe (Text, First, I.Landmarks);
   begin
      F.Queue_Totals (Text, First + 1, Natural'Last);
      pragma
        Assert
          (M.N = Pos'Length
             and then L.N + R.N = Text'Last - First
             and then M.N - 1 <= L.N);
      return (L.N, R.N, M.N, L, R, M);
   end Model;

   procedure Describe_Value
     (Text    : Numbers;
      First   : Positive;
      W       : Witness;
      Forward : Boolean;
      T       : Positive;
      Value   : Integer)
   with
     Pre  =>
       Valid (Text, First, W)
       and then T <= (if Forward then W.Left else W.Right)
       and then Value = (if Forward then W.L.Starts (T) else W.R.Ends (T)),
     Post =>
       Value in 1 - BWT.Max_Length .. BWT.Max_Length - 1
       and then abs Value = Emission (Text, First, W, Forward, T) + 1
       and then Clock (Text, First, W, Forward, T)
                = Clock
                    (Text,
                     First,
                     W,
                     Forward,
                     (if Forward then T - 1 else T + 1))
                  + Boolean'Pos (Value < 0)
   is
   begin
      if Forward then
         pragma Assert ((Value < 0) = FC.Start (Text, W.L.Rows, I.Forward, T));
         pragma Assert (abs Value = W.L.Rows (T));
         pragma Assert (Emission (Text, First, W, True, T) = W.L.Rows (T) - 1);
         pragma
           Assert
             (Clock (Text, First, W, True, T - 1)
                = FC.Group (Text, W.L.Rows, I.Forward, True, T - 1));
         pragma
           Assert
             (FC.Group (Text, W.L.Rows, I.Forward, True, T)
                = FC.Group (Text, W.L.Rows, I.Forward, True, T - 1)
                  + Boolean'Pos (FC.Start (Text, W.L.Rows, I.Forward, T)));
         pragma
           Assert
             (Clock (Text, First, W, True, T)
                = Clock (Text, First, W, True, T - 1)
                  + Boolean'Pos (Value < 0));
      else
         pragma Assert ((Value < 0) = FC.Last (Text, W.R.Rows, I.Backward, T));
         pragma Assert (abs Value = W.R.Rows (T));
         pragma
           Assert (Emission (Text, First, W, False, T) = W.R.Rows (T) - 1);
         pragma
           Assert
             (Clock (Text, First, W, False, T + 1)
                = FC.Group (Text, W.R.Rows, I.Backward, False, T + 1));
         pragma
           Assert
             (FC.Group (Text, W.R.Rows, I.Backward, False, T)
                = FC.Group (Text, W.R.Rows, I.Backward, False, T + 1)
                  + Boolean'Pos (FC.Last (Text, W.R.Rows, I.Backward, T)));
         pragma
           Assert
             (Clock (Text, First, W, False, T)
                = Clock (Text, First, W, False, T + 1)
                  + Boolean'Pos (Value < 0));
      end if;
   end Describe_Value;

   procedure Read_Row
     (Text    : Numbers;
      First   : Positive;
      W       : Witness;
      SA      : Slots;
      Forward : Boolean;
      T       : Positive)
   is
      R : constant Positive := Offset (W, Q.Stream_For (Forward)) + T;
   begin
      if Forward then
         pragma Assert (State.Visible (W.L.A (T), True, True, T));
         pragma Assert (SA (R)'Initialized and then SA (R) = W.L.Starts (T));
      else
         pragma Assert (State.Visible (W.R.A (T), False, True, T));
         pragma Assert (SA (R)'Initialized and then SA (R) = W.R.Ends (T));
      end if;
      Describe_Value (Text, First, W, Forward, T, SA (R));
   end Read_Row;
end BWT_Induced.Suffixes.Fast.Queues;
