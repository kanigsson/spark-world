with BWT_Induced.Suffixes.Fast.Queue_Bounds;
with BWT_Induced.Suffixes.Fast.Naming;

--  Connect the initial LMS placement, the sign change between scans and
--  the final list of signed landmarks to the induction queues.

private package BWT_Induced.Suffixes.Fast.Queue_Setup
  with SPARK_Mode, Ghost
is
   package B renames Fast.Queue_Bounds;
   package M renames B.M;
   package D renames M.D;
   package F renames M.F;
   package I renames M.I;
   use type I.Stream;

   procedure Extent (Text : Numbers; First, K : Positive; W : M.Witness)
   with
     Pre  => M.Valid (Text, First, W) and then (for all V of Text => V <= K),
     Post =>
       W.Left = F.Population (Text, First + 1, K, F.Left)
       and then W.Right = F.Population (Text, First + 1, K, F.Right);

   function Marked_Through
     (W : M.Witness; SA : Slots; C : Natural) return Boolean
   is (SA'First = 1
       and then W.Left <= SA'Last
       and then (for all R in 1 .. W.Left =>
                   (if not W.L.A (R).Forward
                    then
                      SA (R)'Initialized
                      and then SA (R)
                               = (if W.L.A (R).Letter <= C
                                  then W.L.Starts (R)
                                  else W.L.Rows (R)))))
   with Relaxed_Initialization => SA;

   procedure Initial_Places
     (Text : Numbers; Pos : Slots; W : M.Witness; SA : Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       F.Landmarks (Text, Pos)
       and then Pos'Length > 0
       and then M.Valid (Text, Pos (1), W)
       and then SA'First = 1
       and then SA'Last = Text'Last
       and then (for all J in 2 .. Pos'Last =>
                   (declare
                      R : constant Integer :=
                        F.Seed_Cursor
                          (Text, Pos (1), Pos (J) + 1, Text (Pos (J)));
                    begin
                      R in SA'Range
                      and then SA (R)'Initialized
                      and then SA (R) = Pos (J))),
     Post                   => Marked_Through (W, SA, 0);

   procedure Flag_Before
     (Text  : Numbers;
      First : Positive;
      W     : M.Witness;
      SA    : Slots;
      C     : Positive)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       M.Valid (Text, First, W) and then Marked_Through (W, SA, C - 1),
     Post                   =>
       (declare
          Lo : constant Integer := D.End_L (Text, First, C, I.Forward) + 1;
          Hi : constant Natural := D.Remaining (Text, First, 1, C, I.Forward);
        begin
          (if Lo <= Hi
           then
             Lo in 1 .. W.Left
             and then SA (Lo)'Initialized
             and then SA (Lo) = W.L.Rows (Lo)));

   procedure Flag_After
     (Text       : Numbers;
      First      : Positive;
      W          : M.Witness;
      Before, SA : Slots;
      C          : Positive)
   with
     Relaxed_Initialization => (Before, SA),
     Pre                    =>
       M.Valid (Text, First, W)
       and then Marked_Through (W, Before, C - 1)
       and then SA'First = 1
       and then SA'Last = Before'Last
       and then (declare
                   Lo : constant Integer :=
                     D.End_L (Text, First, C, I.Forward) + 1;
                   Hi : constant Natural :=
                     D.Remaining (Text, First, 1, C, I.Forward);
                 begin
                   (for all R in 1 .. W.Left =>
                      (if not W.L.A (R).Forward
                       then
                         SA (R)'Initialized
                         and then SA (R)
                                  = (if Lo <= Hi and then R = Lo
                                     then -W.L.Rows (R)
                                     else Before (R))))),
     Post                   => Marked_Through (W, SA, C);

   function Shape (X : Channel_Values; K : Positive) return Boolean
   is (X'First (1) = 0
       and then X'Last (1) = K - 1
       and then X'First (2) = False
       and then X'Last (2) = True);

   function Edges
     (Text    : Numbers;
      First   : Positive;
      W       : M.Witness;
      X       : Channel_Values;
      Forward : Boolean;
      K       : Positive) return Boolean
   is (M.Valid (Text, First, W)
       and then K <= BWT.Max_Length
       and then Shape (X, K)
       and then (for all C in X'Range (1) =>
                   X (C, True)
                   = (if Forward
                      then D.Remaining (Text, First, 1, C, I.Forward) + 1
                      else D.Remaining (Text, First, 1, C + 1, I.Landmarks))
                   and then X (C, False)
                            = M.Offset (W, I.Backward)
                              + (if Forward
                                 then
                                   D.Remaining (Text, First, 1, C, I.Backward)
                                   + 1
                                 else
                                   D.Remaining
                                     (Text, First, 1, C + 1, I.Backward))));

   procedure Initial_Tables
     (Text     : Numbers;
      First    : Positive;
      W        : M.Witness;
      X, Stamp : Channel_Values;
      Forward  : Boolean;
      K        : Positive)
   with
     Pre  =>
       Edges (Text, First, W, X, Forward, K)
       and then Shape (Stamp, K)
       and then (for all C in Stamp'Range (1) =>
                   Stamp (C, False) = 0 and then Stamp (C, True) = 0),
     Post =>
       M.Tables
         (Text, First, W, X, Stamp, Forward, (if Forward then 0 else W.Right));

   procedure Start
     (Text : Numbers; First, K : Positive; W : M.Witness; SA : Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       M.Valid (Text, First, W)
       and then SA'First = 1
       and then SA'Last = Text'Last
       and then (for all V of Text => V <= K)
       and then Marked_Through (W, SA, K),
     Post                   => M.Ready (W, SA, True, 0);

   function Reversed_Through
     (W : M.Witness; SA : Slots; C : Natural) return Boolean
   is (SA'First = 1
       and then SA'Last in 1 .. BWT.Max_Length - 1
       and then W.Right <= SA'Last - M.Offset (W, I.Backward)
       and then (for all R in 1 .. W.Right =>
                   (if W.R.A (R).Forward
                    then
                      SA (M.Offset (W, I.Backward) + R)'Initialized
                      and then SA (M.Offset (W, I.Backward) + R)
                               = (if W.R.A (R).Letter <= C
                                  then W.R.Ends (R)
                                  else W.R.Starts (R)))))
   with Relaxed_Initialization => SA;

   procedure Completed_Heads
     (Text         : Numbers;
      First        : Positive;
      W            : M.Witness;
      Write, Stamp : Channel_Values)
   with
     Pre  =>
       M.Valid (Text, First, W)
       and then M.Tables (Text, First, W, Write, Stamp, True, W.Left + 1),
     Post =>
       (for all C in Write'Range (1) =>
          Write (C, False)
          = M.Cursor
              (Text,
               First,
               W.R,
               I.Backward,
               True,
               W.Left + 1,
               M.Offset (W, I.Backward),
               C + 1));

   procedure Empty_Clocks (Text : Numbers; First : Positive; W : M.Witness)
   with
     Pre  => M.Valid (Text, First, W),
     Post =>
       M.Clock (Text, First, W, True, 0) = 0
       and then M.Clock (Text, First, W, False, W.Right + 1) = 0;

   procedure Before_Reverse
     (Text : Numbers; First : Positive; W : M.Witness; SA : Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       M.Valid (Text, First, W) and then M.Ready (W, SA, True, W.Left + 1),
     Post                   => Reversed_Through (W, SA, 0);

   function Flip_Low
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
      return Integer
   is (M.Offset (W, I.Backward)
       + D.Remaining (Text, First, 1, C - 1, I.Backward)
       + 1)
   with Pre => M.Valid (Text, First, W);

   function Flip_High
     (Text : Numbers; First : Positive; W : M.Witness; C : Positive)
      return Integer
   is (M.Offset (W, I.Backward) + D.End_L (Text, First, C, I.Backward))
   with Pre => M.Valid (Text, First, W);

   procedure Before_Flip
     (Text  : Numbers;
      First : Positive;
      W     : M.Witness;
      SA    : Slots;
      C     : Positive)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       M.Valid (Text, First, W) and then Reversed_Through (W, SA, C - 1),
     Post                   =>
       (declare
          Lo : constant Integer := Flip_Low (Text, First, W, C);
          Hi : constant Integer := Flip_High (Text, First, W, C);
        begin
          Lo in 1 .. SA'Last + 1
          and then Hi in Lo - 1 .. SA'Last
          and then (for all R in Lo .. Hi =>
                      SA (R)'Initialized
                      and then SA (R) /= 0
                      and then SA (R)
                               in 1 - BWT.Max_Length .. BWT.Max_Length - 1));

   function Flipped (Before, SA : Slots; Lo, Hi : Integer) return Boolean
   is (Before'First = 1
       and then SA'First = 1
       and then SA'Last = Before'Last
       and then SA'Last < BWT.Max_Length
       and then Lo in 1 .. SA'Last + 1
       and then Hi in Lo - 1 .. SA'Last
       and then (for all R in Lo .. Hi =>
                   Before (R)'Initialized
                   and then Before (R)
                            in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then SA (R)'Initialized
                   and then SA (R) in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then abs SA (R) = abs Before (R)
                   and then (SA (R) < 0)
                            = (R = Hi
                               or else (Before (R + 1)'Initialized
                                        and then Before (R + 1) < 0)))
       and then (for all R in SA'Range =>
                   (if R not in Lo .. Hi and then Before (R)'Initialized
                    then SA (R)'Initialized and then SA (R) = Before (R))))
   with Relaxed_Initialization => (Before, SA);

   procedure After_Flip
     (Text       : Numbers;
      First      : Positive;
      W          : M.Witness;
      Before, SA : Slots;
      C          : Positive)
   with
     Relaxed_Initialization => (Before, SA),
     Pre                    =>
       M.Valid (Text, First, W)
       and then Reversed_Through (W, Before, C - 1)
       and then Flipped
                  (Before,
                   SA,
                   Flip_Low (Text, First, W, C),
                   Flip_High (Text, First, W, C)),
     Post                   => Reversed_Through (W, SA, C);

   procedure Start_Reverse
     (Text : Numbers; First, K : Positive; W : M.Witness; SA : Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       M.Valid (Text, First, W)
       and then SA'First = 1
       and then SA'Last = Text'Last
       and then (for all V of Text => V <= K)
       and then Reversed_Through (W, SA, K),
     Post                   => M.Ready (W, SA, False, W.Right);

   procedure Named (Text : Numbers; Pos : Slots; W : M.Witness; SA : Slots)
   with
     Relaxed_Initialization => SA,
     Pre                    =>
       F.Landmarks (Text, Pos)
       and then Pos'Length > 0
       and then M.Valid (Text, Pos (1), W)
       and then W.M = Pos'Length
       and then M.Ready (W, SA, False, 0),
     Post                   =>
       (for all J in 1 .. W.M => SA (J)'Initialized)
       and then Fast.Naming.Signed_List
                  (Text, Pos, W.Seeds.Rows, SA (1 .. W.M));
end BWT_Induced.Suffixes.Fast.Queue_Setup;
