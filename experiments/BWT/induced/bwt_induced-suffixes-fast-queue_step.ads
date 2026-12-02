with BWT_Induced.Suffixes.Fast.Queues;

--  Connect a source row to its actual output slot, signed position and
--  cursor update. Advancing the scan also preserves every other bucket.

private package BWT_Induced.Suffixes.Fast.Queue_Step
  with SPARK_Mode, Ghost
is
   package M renames Fast.Queues;
   package Q renames M.Q;
   package D renames M.D;
   package I renames M.I;
   package S renames M.S;
   package F renames M.F;
   use type I.Stream;

   type Insertion is record
      P, Slot : Positive;
      C       : Natural;
      Side    : Boolean;
      Word    : Integer;
   end record;

   function Active
     (Text    : Numbers;
      First   : Positive;
      W       : M.Witness;
      Forward : Boolean;
      T       : Natural) return Boolean
   is (M.Valid (Text, First, W)
       and then T <= (if Forward then W.Left else W.Right)
       and then (Forward or else T > 0));

   function Event
     (Text    : Numbers;
      First   : Positive;
      W       : M.Witness;
      Forward : Boolean;
      T       : Natural) return Insertion
   with
     Pre  => Active (Text, First, W, Forward, T),
     Post =>
       (declare
          P     : constant Positive := M.Emission (Text, First, W, Forward, T);
          Phase : constant D.Phase := Q.Destination (Text, P, Forward);
          V     : constant M.Segment := M.Pick (W, Phase);
          R     : constant Natural := D.Row (Text, First, P, Phase);
        begin
          R in V.Rows'Range
          and then Event'Result.P = P
          and then Event'Result.C = Text (P) - 1
          and then Event'Result.Side = (Phase /= I.Backward)
          and then Event'Result.Slot = M.Offset (W, Phase) + R
          and then Event'Result.Word
                   = (if Forward then V.Starts (R) else V.Ends (R))
          and then Event'Result.Slot in Text'Range);

   procedure Prepare
     (Text     : Numbers;
      First    : Positive;
      W        : M.Witness;
      B, Stamp : Channel_Values;
      Forward  : Boolean;
      T        : Natural)
   with
     Pre  =>
       Active (Text, First, W, Forward, T)
       and then M.Tables (Text, First, W, B, Stamp, Forward, T)
       and then (for all V of Text => V - 1 in B'Range (1)),
     Post =>
       (declare
          Op : constant Insertion := Event (Text, First, W, Forward, T);
        begin
          Op.C in B'Range (1)
          and then Op.Slot = B (Op.C, Op.Side)
          and then Op.P in First .. Text'Last
          and then Op.Side
                   = (if Forward
                      then Text (Op.P - 1) >= Text (Op.P)
                      else Text (Op.P - 1) > Text (Op.P))
          and then Op.Word
                   = M.FC.Mark
                       (Op.P,
                        T = 0
                        or else Stamp (Op.C, Op.Side)
                                /= M.Clock (Text, First, W, Forward, T))
          and then (if T = 0 then Stamp (Op.C, Op.Side) = 0));

   function Same_Shape (B, Other : Channel_Values) return Boolean
   is (B'First (1) = Other'First (1)
       and then B'Last (1) = Other'Last (1)
       and then B'First (2) = Other'First (2)
       and then B'Last (2) = Other'Last (2));

   function Changed
     (B, Stamp, B1, Stamp1 : Channel_Values;
      Op                   : Insertion;
      Forward              : Boolean;
      G                    : Natural) return Boolean
   is (Same_Shape (B, Stamp)
       and then Same_Shape (B, B1)
       and then Same_Shape (B, Stamp1)
       and then (for all C in B'Range (1) =>
                   (for all Side in B'Range (2) =>
                      (if C = Op.C and then Side = Op.Side
                       then
                         B (C, Side) in -BWT.Max_Length .. 3 * BWT.Max_Length
                         and then B1 (C, Side)
                                  = B (C, Side) + (if Forward then 1 else -1)
                       else B1 (C, Side) = B (C, Side))
                      and then Stamp1 (C, Side)
                               = (if C = Op.C and then Side = Op.Side
                                  then G
                                  else Stamp (C, Side)))));

   procedure Advance
     (Text                 : Numbers;
      First                : Positive;
      W                    : M.Witness;
      B, Stamp, B1, Stamp1 : Channel_Values;
      Before, After        : Slots;
      Forward              : Boolean;
      T                    : Natural)
   with
     Relaxed_Initialization => (Before, After),
     Pre                    =>
       Active (Text, First, W, Forward, T)
       and then M.Tables (Text, First, W, B, Stamp, Forward, T)
       and then M.Ready (W, Before, Forward, T)
       and then (declare
                   Op : constant Insertion :=
                     Event (Text, First, W, Forward, T);
                 begin
                   Changed
                     (B,
                      Stamp,
                      B1,
                      Stamp1,
                      Op,
                      Forward,
                      M.Clock (Text, First, W, Forward, T))
                   and then M.State.Changed (Before, After, Op.Slot, Op.Word)),
     Post                   =>
       M.Tables (Text, First, W, B1, Stamp1, Forward, S.Next_Time (T, Forward))
       and then M.Ready (W, After, Forward, S.Next_Time (T, Forward));
end BWT_Induced.Suffixes.Fast.Queue_Step;
