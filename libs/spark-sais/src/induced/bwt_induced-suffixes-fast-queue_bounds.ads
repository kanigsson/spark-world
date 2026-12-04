with BWT_Induced.Suffixes.Fast.Queues;
with BWT_Induced.Suffixes.Fast.Stamps;

--  Split each letter bucket into the rows produced by the forward scan
--  and those produced by the reverse scan.

private package BWT_Induced.Suffixes.Fast.Queue_Bounds
  with SPARK_Mode, Ghost
is
   package M renames Fast.Queues;
   package Q renames M.Q;
   package D renames M.D;
   package I renames M.I;
   package S renames M.S;
   package F renames D.F;
   package O renames D.O;
   use type I.Stream;
   use type O.Relation;

   procedure Ranges
     (Text  : Numbers;
      First : Positive;
      W     : M.Witness;
      Phase : D.Phase;
      C     : Positive)
   with
     Pre  => M.Valid (Text, First, W) and then Phase /= I.Landmarks,
     Post =>
       (declare
          V        : constant M.Segment := M.Pick (W, Phase);
          Lo       : constant Natural :=
            D.Remaining (Text, First, 1, C - 1, Phase);
          Hi       : constant Natural :=
            D.Remaining (Text, First, 1, C, Phase);
          Break_At : constant Integer := D.End_L (Text, First, C, Phase);
        begin
          Break_At in Lo .. Hi
          and then Hi <= V.N
          and then Break_At
                   = Lo + F.Occ (Text, First + 1, C, True, Phase = I.Forward)
          and then (for all R in 1 .. V.N =>
                      ((R in Lo + 1 .. Break_At)
                       = (V.A (R).Letter = C and then V.A (R).Forward))
                      and then ((R in Break_At + 1 .. Hi)
                                = (V.A (R).Letter = C
                                   and then not V.A (R).Forward))));

   procedure Initialize_Channel
     (Text    : Numbers;
      First   : Positive;
      W       : M.Witness;
      Phase   : D.Phase;
      Forward : Boolean;
      C       : Positive)
   with
     Pre  =>
       M.Valid (Text, First, W)
       and then (if Forward then Phase /= I.Landmarks else Phase /= I.Forward),
     Post =>
       (declare
          V    : constant M.Segment := M.Pick (W, Phase);
          Feed : constant M.Segment := M.Pick (W, Q.Stream_For (Forward));
          Time : constant Natural := (if Forward then 0 else W.Right);
        begin
          M.Cursor
            (Text, First, V, Phase, Forward, Time, M.Offset (W, Phase), C)
          = M.Offset (W, Phase)
            + (if Forward
               then D.Remaining (Text, First, 1, C - 1, Phase) + 1
               else D.Remaining (Text, First, 1, C, Phase))
          and then M.Marks.Previous (Text, Feed.Rows, V.A, C, Forward, Time)
                   = 0);

   procedure Left_Filled
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
   with
     Pre  => M.Valid (Text, First, W),
     Post =>
       M.Cursor
         (Text,
          First,
          W.R,
          I.Backward,
          True,
          W.Left + 1,
          M.Offset (W, I.Backward),
          C)
       = M.Offset (W, I.Backward) + D.End_L (Text, First, C, I.Backward) + 1;

   procedure Seed_Marks
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
   with
     Pre  => M.Valid (Text, First, W),
     Post =>
       (declare
          Break_At : constant Integer := D.End_L (Text, First, C, I.Forward);
          Hi       : constant Natural :=
            D.Remaining (Text, First, 1, C, I.Forward);
        begin
          Break_At in 0 .. Hi
          and then Hi <= W.Left
          and then (for all R in W.L.Rows'Range =>
                      ((R in Break_At + 1 .. Hi)
                       = (W.L.A (R).Letter = C and then not W.L.A (R).Forward))
                      and then (if R in Break_At + 1 .. Hi
                                then
                                  W.L.Starts (R)
                                  = M.FC.Mark
                                      (W.L.Rows (R), R = Break_At + 1))));

   procedure Last_L
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
   with
     Pre  => M.Valid (Text, First, W),
     Post =>
       (declare
          Lo : constant Natural :=
            D.Remaining (Text, First, 1, C - 1, I.Backward);
          Hi : constant Integer := D.End_L (Text, First, C, I.Backward);
        begin
          (if Lo < Hi then Hi in W.R.Rows'Range and then W.R.Ends (Hi) < 0)
          and then (for all R in Lo + 1 .. Hi - 1 =>
                      ((W.R.Ends (R) < 0) = (W.R.Starts (R + 1) < 0))));
end BWT_Induced.Suffixes.Fast.Queue_Bounds;
