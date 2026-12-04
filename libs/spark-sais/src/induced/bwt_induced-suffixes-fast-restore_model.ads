with BWT_Induced.Suffixes.Fast.Cursors;
with BWT_Induced.Suffixes.Fast.Scans;
with BWT_Induced.Suffixes.Fast.Induction;
with BWT_Induced.Suffixes.Fast.Tags;

private package BWT_Induced.Suffixes.Fast.Restore_Model
  with SPARK_Mode, Ghost
is
   package C renames Fast.Cursors;
   package E renames C.E;
   package S renames E.S;
   package L renames E.L;
   package F renames E.F;
   package O renames E.O;
   package State renames Fast.Scans;

   type Witness (N : Positive) is record
      Seeds, Loc : Slots (1 .. N);
      Full       : Positions (1 .. N);
      A          : S.Insertions (1 .. N);
      W          : State.Images (1 .. N);
   end record;

   function Certified (Text : Numbers; M : Witness) return Boolean
   is (Text'First = 1
       and then Text'Last = M.N
       and then L.Placed (Text, M.Seeds, M.Loc)
       and then E.Describes (Text, M.Loc, M.Full, M.A)
       and then State.Valid (M.A, M.W)
       and then (for all I in 1 .. M.N =>
                   M.W (I).Initial = M.Seeds (I)
                   and then M.W (I).Position = M.Full (I)
                   and then M.W (I).Forward
                            = L.Forward_Value (Text, M.Seeds (I), M.Full (I))
                   and then M.W (I).Backward
                            = L.Backward_Value (Text, M.Full (I))));

   function Model (Text : Numbers; Seeds : Slots) return Witness
   with
     Pre  => O.Seeded (Text, Seeds),
     Post =>
       Model'Result.N = Text'Last
       and then Model'Result.Seeds = Seeds
       and then Certified (Text, Model'Result);

   function In_State
     (Text    : Numbers;
      M       : Witness;
      SA      : Slots;
      B       : Bucket_Values;
      Forward : Boolean;
      Time    : Natural) return Boolean
   is (Certified (Text, M)
       and then C.Exact (Text, M.A, B, Forward, Time)
       and then (if Forward
                 then State.Forward_State (M.A, M.W, SA, Time)
                 else State.Backward_State (M.A, M.W, SA, Time)));

   procedure Start
     (Text : Numbers; M : Witness; SA : Slots; Head : Bucket_Values)
   with
     Pre  =>
       Certified (Text, M)
       and then SA'First = 1
       and then SA = M.Seeds
       and then Head'First = 0
       and then Head'Last in 0 .. BWT.Max_Length - 1
       and then (for all D in Head'Range =>
                   Head (D) = F.Through (Text, 1, D) + 1),
     Post => In_State (Text, M, SA, Head, True, 0);

   procedure Turn
     (Text : Numbers; M : Witness; SA : Slots; Head, Tail : Bucket_Values)
   with
     Pre  =>
       Certified (Text, M)
       and then In_State (Text, M, SA, Head, True, M.N + 1)
       and then Tail'First = 0
       and then Tail'Last in 0 .. BWT.Max_Length - 1
       and then (for all D in Tail'Range =>
                   Tail (D) = F.Through (Text, 1, D + 1)),
     Post => In_State (Text, M, SA, Tail, False, M.N);

   procedure Finish
     (Text : Numbers; M : Witness; SA : Slots; Tail : Bucket_Values)
   with
     Pre  => In_State (Text, M, SA, Tail, False, 0),
     Post => Fast.Induction.At_Ranks (Text, SA);

   function Emit
     (Text : Numbers; M : Witness; Forward : Boolean; Time : Natural)
      return Natural
   is (E.Output (Text, M.Seeds, M.Full, Forward, Time))
   with
     Pre  =>
       Certified (Text, M)
       and then Time <= M.N
       and then (Forward or else Time > 0),
     Post => Emit'Result <= M.N;

   function Target
     (Text : Numbers; M : Witness; Forward : Boolean; Time : Natural)
      return Natural
   is (declare
         P : constant Natural := Emit (Text, M, Forward, Time);
       begin
         (if P = 0 then 0 else L.Row (Text, P)))
   with
     Pre  =>
       Certified (Text, M)
       and then Time <= M.N
       and then (Forward or else Time > 0),
     Post => Target'Result <= M.N;

   function Stored
     (Text : Numbers; P : Positive; Forward : Boolean) return Tags.Row
   is (Tags.Store
         (P,
          (if Forward
           then Text (Positive'Max (1, P - 1)) < Text (P)
           else Text (Positive'Max (1, P - 1)) > Text (P))))
   with Pre => O.Word (Text) and then P in Text'Range;

   procedure Prepare
     (Text    : Numbers;
      M       : Witness;
      SA      : Slots;
      B       : Bucket_Values;
      Forward : Boolean;
      Time    : Natural)
   with
     Pre  =>
       In_State (Text, M, SA, B, Forward, Time)
       and then Time <= M.N
       and then (Forward or else Time > 0)
       and then (for all V of Text => V - 1 in B'Range),
     Post =>
       (declare
          P : constant Natural := Emit (Text, M, Forward, Time);
          R : constant Natural := Target (Text, M, Forward, Time);
        begin
          State.Single_Write (M.A, Forward, Time, R)
          and then (if Time = 0
                    then P = M.N
                    else
                      SA (Time)
                      = (if Forward
                         then M.W (Time).Forward
                         else M.W (Time).Backward)
                      and then P = L.Emitted (SA (Time)))
          and then (if Time > 0 and then not Forward
                    then Tags.Payload (SA (Time)) = M.W (Time).Position)
          and then (if P = 0
                    then R = 0
                    else
                      R in 1 .. M.N
                      and then M.A (R).Letter = Text (P)
                      and then B (Text (P) - 1) = R
                      and then (if Forward then R > Time else R < Time)
                      and then Stored (Text, P, Forward)
                               = (if Forward
                                  then M.W (R).Forward
                                  else M.W (R).Backward)));
   procedure Advance
     (Text          : Numbers;
      M             : Witness;
      Before, After : Slots;
      B, Next       : Bucket_Values;
      Forward       : Boolean;
      Time          : Natural)
   with
     Pre  =>
       In_State (Text, M, Before, B, Forward, Time)
       and then Time <= M.N
       and then (Forward or else Time > 0)
       and then After'First = 1
       and then After'Last = M.N
       and then Next'First = 0
       and then Next'Last = B'Last
       and then (declare
                   R : constant Natural := Target (Text, M, Forward, Time);
                 begin
                   State.Single_Write (M.A, Forward, Time, R)
                   and then C.Changed (B, Next, M.A, Forward, R)
                   and then (for all J in After'Range =>
                               After (J)
                               = (if J = R
                                  then
                                    (if Forward
                                     then M.W (J).Forward
                                     else M.W (J).Backward)
                                  elsif J = Time
                                  then
                                    (if Forward
                                     then State.Flip (M.W (J).Forward)
                                     else M.W (J).Position)
                                  else Before (J)))),
     Post =>
       In_State (Text, M, After, Next, Forward, S.Next_Time (Time, Forward));
end BWT_Induced.Suffixes.Fast.Restore_Model;
