with BWT_Induced.Suffixes.Fast.Stamps;

package body BWT_Induced.Suffixes.Fast.Queue_Step
  with SPARK_Mode
is
   use type Positions;
   function Event
     (Text    : Numbers;
      First   : Positive;
      W       : M.Witness;
      Forward : Boolean;
      T       : Natural) return Insertion
   is
      P     : constant Positive := M.Emission (Text, First, W, Forward, T);
      Phase : constant D.Phase := Q.Destination (Text, P, Forward);
      V     : constant M.Segment := M.Pick (W, Phase);
   begin
      Q.Produced
        (Text, First, M.Pick (W, Q.Stream_For (Forward)).Rows, Forward, T);
      pragma Assert (M.Represents (Text, First, Phase, V));
      declare
         R : constant Positive := D.Row (Text, First, P, Phase);
      begin
         return
           (P,
            M.Offset (W, Phase) + R,
            Text (P) - 1,
            Phase /= I.Backward,
            (if Forward then V.Starts (R) else V.Ends (R)));
      end;
   end Event;

   procedure Prepare
     (Text     : Numbers;
      First    : Positive;
      W        : M.Witness;
      B, Stamp : Channel_Values;
      Forward  : Boolean;
      T        : Natural)
   is
      Op    : constant Insertion := Event (Text, First, W, Forward, T);
      Phase : constant D.Phase := M.Channel (Forward, Op.Side);
      V     : constant M.Segment := M.Pick (W, Phase);
      Feed  : constant Positions := M.Pick (W, Q.Stream_For (Forward)).Rows;
      R     : constant Natural := D.Row (Text, First, Op.P, Phase);
      C     : constant Positive := Text (Op.P);
   begin
      Q.Produced (Text, First, Feed, Forward, T);
      pragma
        Assert
          (Phase = Q.Destination (Text, Op.P, Forward)
             and then R in V.Rows'Range
             and then V.Rows (R) = Op.P);
      Q.Bounds (Text, First, Phase, V.Rows, V.A, C);
      S.Destination
        (V.A,
         R,
         D.Remaining (Text, First, 1, C - 1, Phase),
         D.Remaining (Text, First, 1, C, Phase));
      M.Marks.At_Write (Text, First, Phase, V.Rows, Feed, V.A, Forward, T);
      pragma
        Assert
          (Stamp (Op.C, Op.Side)
             = M.Marks.Previous (Text, Feed, V.A, C, Forward, T));
      pragma Assert (Op.Word = M.FC.Signed (Text, V.Rows, Phase, Forward, R));
   end Prepare;

   procedure Advance
     (Text                 : Numbers;
      First                : Positive;
      W                    : M.Witness;
      B, Stamp, B1, Stamp1 : Channel_Values;
      Before, After        : Slots;
      Forward              : Boolean;
      T                    : Natural)
   is
      Op   : constant Insertion := Event (Text, First, W, Forward, T);
      Next : constant Natural := S.Next_Time (T, Forward);
      Feed : constant Positions := M.Pick (W, Q.Stream_For (Forward)).Rows;
      function Updated (BSide : Boolean) return Boolean
      is (declare
            Phase : constant D.Phase := M.Channel (Forward, BSide);
            V     : constant M.Segment := M.Pick (W, Phase);
          begin
            (for all K in B'Range (1) =>
               B1 (K, BSide)
               = M.Cursor
                   (Text,
                    First,
                    V,
                    Phase,
                    Forward,
                    Next,
                    M.Offset (W, Phase),
                    K + 1)
               and then Stamp1 (K, BSide)
                        = M.Marks.Previous
                            (Text, Feed, V.A, K + 1, Forward, Next))
            and then (if Forward
                      then
                        M.State.Ready
                          (V.A,
                           V.Starts,
                           After,
                           M.Offset (W, Phase),
                           True,
                           BSide,
                           Next)
                      else
                        M.State.Ready
                          (V.A,
                           V.Ends,
                           After,
                           M.Offset (W, Phase),
                           False,
                           not BSide,
                           Next)))
      with
        Pre =>
          M.Valid (Text, First, W)
          and then B'First (1) = 0
          and then B'Last (1) in 0 .. BWT.Max_Length - 1
          and then Same_Shape (B, B1)
          and then Same_Shape (B, Stamp1)
          and then B'First (2) = False
          and then B'Last (2) = True
          and then M.FC.Usable (Text, Feed);
      procedure One (Side : Boolean)
      with
        Pre  =>
          Active (Text, First, W, Forward, T)
          and then M.Tables (Text, First, W, B, Stamp, Forward, T)
          and then M.Ready (W, Before, Forward, T)
          and then Op = Event (Text, First, W, Forward, T)
          and then Next = S.Next_Time (T, Forward)
          and then Feed'First = 1
          and then Feed = M.Pick (W, Q.Stream_For (Forward)).Rows
          and then Changed
                     (B,
                      Stamp,
                      B1,
                      Stamp1,
                      Op,
                      Forward,
                      M.Clock (Text, First, W, Forward, T))
          and then M.State.Changed (Before, After, Op.Slot, Op.Word),
        Post => Updated (Side)
      is
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", M.State.Ready);
      begin
         declare
            Phase : constant D.Phase := M.Channel (Forward, Side);
            V     : constant M.Segment := M.Pick (W, Phase);
            Base  : constant Natural := M.Offset (W, Phase);
            R     : constant Natural :=
              (if Op.Side = Side then D.Row (Text, First, Op.P, Phase) else 0);
         begin
            Q.Unique_Write (Text, First, Phase, V.Rows, Feed, V.A, Forward, T);
            pragma
              Assert
                (for all J in V.A'Range =>
                   ((V.A (J).Forward = Forward and then V.A (J).Source = T)
                    = (R = J)));
            pragma
              Assert
                (if R > 0
                   then V.Rows (R) = Op.P and then V.A (R).Letter = Op.C + 1);
            for C in B'Range (1) loop
               pragma
                 Assert
                   (B (C, Side)
                      = M.Cursor
                          (Text, First, V, Phase, Forward, T, Base, C + 1));
               pragma
                 Assert
                   (Stamp (C, Side)
                      = M.Marks.Previous (Text, Feed, V.A, C + 1, Forward, T));
               S.Tick (V.A, Forward, T, R, C + 1);
               Fast.Stamps.Ticked (V.A, Forward, T, R, C + 1);
               pragma
                 Assert
                   (B1 (C, Side)
                      = M.Cursor
                          (Text, First, V, Phase, Forward, Next, Base, C + 1));
               pragma
                 Assert
                   (Stamp1 (C, Side)
                      = M.Marks.Previous
                          (Text, Feed, V.A, C + 1, Forward, Next));
               pragma
                 Loop_Invariant
                   (for all K in 0 .. C =>
                      B1 (K, Side)
                      = M.Cursor
                          (Text, First, V, Phase, Forward, Next, Base, K + 1)
                      and then Stamp1 (K, Side)
                               = M.Marks.Previous
                                   (Text, Feed, V.A, K + 1, Forward, Next));
            end loop;
            pragma
              Assert (if R = 0 then Op.Slot not in Base + 1 .. Base + V.N);
            if Forward then
               M.State.Advance
                 (V.A,
                  V.Starts,
                  Before,
                  After,
                  Base,
                  True,
                  Side,
                  T,
                  R,
                  Op.Slot,
                  Op.Word);
            else
               M.State.Advance
                 (V.A,
                  V.Ends,
                  Before,
                  After,
                  Base,
                  False,
                  not Side,
                  T,
                  R,
                  Op.Slot,
                  Op.Word);
            end if;
         end;
      end One;
   begin
      One (False);
      One (True);
   end Advance;
end BWT_Induced.Suffixes.Fast.Queue_Step;
