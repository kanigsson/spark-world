with BWT_Induced.Suffixes.Fast.Queue_Marks;
with BWT_Induced.Suffixes.Fast.Queue_State;

--  The witness lists the positions, insertion events and boundary marks
--  for the two scans and for their output list of landmarks.

private package BWT_Induced.Suffixes.Fast.Queues
  with SPARK_Mode, Ghost
is
   package Marks renames Fast.Queue_Marks;
   package Q renames Marks.Q;
   package FC renames Marks.FC;
   package D renames Q.D;
   package I renames D.I;
   package F renames D.F;
   package S renames Q.S;
   package State renames Fast.Queue_State;
   use type I.Stream;
   use type Positions;

   type Segment (N : Natural) is record
      Rows         : Positions (1 .. N);
      A            : S.Insertions (1 .. N);
      Starts, Ends : Slots (1 .. N);
   end record;

   function Represents
     (Text : Numbers; First : Positive; Phase : D.Phase; V : Segment)
      return Boolean
   is (Q.Describes (Text, First, Phase, V.Rows, V.A)
       and then (for all R in V.Rows'Range =>
                   V.Starts (R) in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then V.Ends (R)
                            in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then V.Starts (R)
                            = FC.Signed (Text, V.Rows, Phase, True, R)
                   and then V.Ends (R)
                            = FC.Signed (Text, V.Rows, Phase, False, R)
                   and then (if Phase = I.Forward and then V.A (R).Forward
                             then V.A (R).Source < R
                             elsif Phase = I.Backward
                               and then not V.A (R).Forward
                             then V.A (R).Source > R)));

   function Describe
     (Text : Numbers; First : Positive; Phase : D.Phase) return Segment
   with
     Pre  => D.Valid (Text, First),
     Post =>
       Represents (Text, First, Phase, Describe'Result)
       and then Describe'Result.Rows = D.All_Rows (Text, First, Phase);

   type Witness (Left, Right, M : Natural) is record
      L     : Segment (Left);
      R     : Segment (Right);
      Seeds : Segment (M);
   end record;

   function Valid
     (Text : Numbers; First : Positive; W : Witness) return Boolean
   is (Represents (Text, First, I.Forward, W.L)
       and then Represents (Text, First, I.Backward, W.R)
       and then Represents (Text, First, I.Landmarks, W.Seeds)
       and then W.M > 0
       and then W.Left + W.Right = Text'Last - First
       and then Natural'Max (W.Left, W.M) + W.Right <= Text'Last);

   function Model (Text : Numbers; Pos : Slots) return Witness
   with
     Pre  =>
       D.O.Word (Text)
       and then F.Landmarks (Text, Pos)
       and then Pos'Length > 0,
     Post =>
       Valid (Text, Pos (1), Model'Result)
       and then Model'Result.M = Pos'Length
       and then Model'Result.Seeds.Rows
                = D.All_Rows (Text, Pos (1), I.Landmarks);

   function Channel (Forward, Side : Boolean) return D.Phase
   is (if not Side
       then I.Backward
       elsif Forward
       then I.Forward
       else I.Landmarks);

   function Pick (W : Witness; Phase : D.Phase) return Segment
   is (case Phase is
         when I.Forward   => W.L,
         when I.Backward  => W.R,
         when I.Landmarks => W.Seeds);

   function Offset (W : Witness; Phase : D.Phase) return Natural
   is (if Phase = I.Backward then Natural'Max (W.Left, W.M) else 0);

   function Cursor
     (Text      : Numbers;
      First     : Positive;
      V         : Segment;
      Phase     : D.Phase;
      Forward   : Boolean;
      T, Offset : Natural;
      C         : Positive) return Integer
   is (Offset
       + (if Forward
          then
            D.Remaining (Text, First, 1, C - 1, Phase)
            + 1
            + S.Count (V.A, C, True, T, V.N)
          else
            D.Remaining (Text, First, 1, C, Phase)
            - S.Count (V.A, C, False, T, V.N)))
   with
     Pre  =>
       Represents (Text, First, Phase, V) and then Offset <= BWT.Max_Length,
     Post => Cursor'Result in -BWT.Max_Length .. 3 * BWT.Max_Length;

   function Tables
     (Text     : Numbers;
      First    : Positive;
      W        : Witness;
      B, Stamp : Channel_Values;
      Forward  : Boolean;
      T        : Natural) return Boolean
   is (Valid (Text, First, W)
       and then B'First (1) = 0
       and then B'Last (1) in 0 .. BWT.Max_Length - 1
       and then B'First (2) = False
       and then B'Last (2) = True
       and then Stamp'First (1) = 0
       and then Stamp'Last (1) = B'Last (1)
       and then Stamp'First (2) = False
       and then Stamp'Last (2) = True
       and then (for all C in B'Range (1) =>
                   (for all Side in Boolean =>
                      (declare
                         P : constant D.Phase := Channel (Forward, Side);
                       begin
                         B (C, Side)
                         = Cursor
                             (Text,
                              First,
                              Pick (W, P),
                              P,
                              Forward,
                              T,
                              Offset (W, P),
                              C + 1)
                         and then Stamp (C, Side)
                                  = Marks.Previous
                                      (Text,
                                       Pick (W, Q.Stream_For (Forward)).Rows,
                                       Pick (W, P).A,
                                       C + 1,
                                       Forward,
                                       T)))));

   function Ready
     (W : Witness; SA : Slots; Forward : Boolean; T : Natural) return Boolean
   is (if Forward
       then
         State.Ready (W.L.A, W.L.Starts, SA, 0, True, True, T)
         and then State.Ready
                    (W.R.A,
                     W.R.Starts,
                     SA,
                     Offset (W, I.Backward),
                     True,
                     False,
                     T)
       else
         State.Ready (W.Seeds.A, W.Seeds.Ends, SA, 0, False, False, T)
         and then State.Ready
                    (W.R.A,
                     W.R.Ends,
                     SA,
                     Offset (W, I.Backward),
                     False,
                     True,
                     T))
   with Relaxed_Initialization => SA;

   function Clock
     (Text    : Numbers;
      First   : Positive;
      W       : Witness;
      Forward : Boolean;
      T       : Natural) return Natural
   is (Marks.Label (Text, Pick (W, Q.Stream_For (Forward)).Rows, Forward, T))
   with Pre => Valid (Text, First, W), Post => Clock'Result <= Text'Last;

   function Emission
     (Text    : Numbers;
      First   : Positive;
      W       : Witness;
      Forward : Boolean;
      T       : Natural) return Positive
   is (Q.Emit (Text, First, Pick (W, Q.Stream_For (Forward)).Rows, Forward, T))
   with
     Pre  =>
       Valid (Text, First, W)
       and then T <= (if Forward then W.Left else W.Right)
       and then (Forward or else T > 0),
     Post => Emission'Result in First .. Text'Last;

   procedure Read_Row
     (Text    : Numbers;
      First   : Positive;
      W       : Witness;
      SA      : Slots;
      Forward : Boolean;
      T       : Positive)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       Valid (Text, First, W)
       and then Ready (W, SA, Forward, T)
       and then T <= (if Forward then W.Left else W.Right),
     Post                   =>
       (declare
          R : constant Positive := Offset (W, Q.Stream_For (Forward)) + T;
        begin
          R in SA'Range
          and then SA (R)'Initialized
          and then SA (R) in 1 - BWT.Max_Length .. BWT.Max_Length - 1
          and then abs SA (R) = Emission (Text, First, W, Forward, T) + 1
          and then Clock (Text, First, W, Forward, T)
                   = Clock
                       (Text,
                        First,
                        W,
                        Forward,
                        (if Forward then T - 1 else T + 1))
                     + Boolean'Pos (SA (R) < 0));
end BWT_Induced.Suffixes.Fast.Queues;
