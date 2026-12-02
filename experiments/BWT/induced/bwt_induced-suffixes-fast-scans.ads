with BWT_Induced.Suffixes.Fast.Schedule;
with BWT_Induced.Suffixes.Fast.Tags;

private package BWT_Induced.Suffixes.Fast.Scans
  with SPARK_Mode, Ghost
is
   package S renames Fast.Schedule;
   type Contents is record
      Initial, Forward, Backward : Tags.Row;
      Position                   : Positive;
   end record;
   type Images is array (Positive range <>) of Contents;

   function Flip (V : Tags.Row) return Tags.Row
   is (if V < Tags.Flag then V + Tags.Flag else V - Tags.Flag);

   function Valid (A : S.Insertions; W : Images) return Boolean
   is (A'First = 1
       and then A'Last in 2 .. BWT.Max_Length - 1
       and then W'First = 1
       and then W'Last = A'Last
       and then (for all I in A'Range =>
                   W (I).Position in A'Range
                   and then (if A (I).Forward
                             then
                               A (I).Source < I
                               and then W (I).Backward = Flip (W (I).Forward)
                             else
                               A (I).Source in I + 1 .. A'Last
                               and then W (I).Initial = W (I).Forward)));

   function During_Forward
     (V : S.Insertion; W : Contents; R : Positive; Time : Natural)
      return Tags.Row
   is (declare
         K : constant Tags.Row :=
           (if V.Forward and then V.Source < Time
            then W.Forward
            else W.Initial);
       begin
         (if R < Time then Flip (K) else K));

   function Forward_State
     (A : S.Insertions; W : Images; SA : Slots; Time : Natural) return Boolean
   is (Valid (A, W)
       and then SA'First = 1
       and then SA'Last = A'Last
       and then Time <= A'Last + 1
       and then (for all R in SA'Range =>
                   SA (R) = During_Forward (A (R), W (R), R, Time)));

   function Backward_State
     (A : S.Insertions; W : Images; SA : Slots; Time : Natural) return Boolean
   is (Valid (A, W)
       and then SA'First = 1
       and then SA'Last = A'Last
       and then Time <= A'Last
       and then (for all R in SA'Range =>
                   (if R > Time
                    then SA (R) = W (R).Position
                    elsif A (R).Forward or else A (R).Source > Time
                    then SA (R) = W (R).Backward)));

   function Single_Write
     (A : S.Insertions; Forward : Boolean; Time, Target : Natural)
      return Boolean
   is (Target <= A'Last
       and then (for all R in A'Range =>
                   ((A (R).Forward = Forward and then A (R).Source = Time)
                    = (R = Target))));

   procedure Read_Forward
     (A : S.Insertions; W : Images; SA : Slots; Time : Positive)
   with
     Pre  => Forward_State (A, W, SA, Time) and then Time in SA'Range,
     Post => SA (Time) = W (Time).Forward;

   procedure Advance_Forward
     (A             : S.Insertions;
      W             : Images;
      Before, After : Slots;
      Time, Target  : Natural)
   with
     Pre  =>
       Forward_State (A, W, Before, Time)
       and then Time <= A'Last
       and then Single_Write (A, True, Time, Target)
       and then After'First = 1
       and then After'Last = A'Last
       and then (for all R in After'Range =>
                   After (R)
                   = (if R = Target
                      then W (R).Forward
                      elsif R = Time
                      then Flip (W (R).Forward)
                      else Before (R))),
     Post => Forward_State (A, W, After, Time + 1);

   procedure Reverse_Scan (A : S.Insertions; W : Images; SA : Slots)
   with
     Pre  => Valid (A, W) and then Forward_State (A, W, SA, A'Last + 1),
     Post => Backward_State (A, W, SA, A'Last);

   procedure Read_Backward
     (A : S.Insertions; W : Images; SA : Slots; Time : Positive)
   with
     Pre  => Backward_State (A, W, SA, Time) and then Time in SA'Range,
     Post => SA (Time) = W (Time).Backward;

   procedure Advance_Backward
     (A             : S.Insertions;
      W             : Images;
      Before, After : Slots;
      Time          : Positive;
      Target        : Natural)
   with
     Pre  =>
       Backward_State (A, W, Before, Time)
       and then Single_Write (A, False, Time, Target)
       and then After'First = 1
       and then After'Last = A'Last
       and then (for all R in After'Range =>
                   After (R)
                   = (if R = Target
                      then W (R).Backward
                      elsif R = Time
                      then W (R).Position
                      else Before (R))),
     Post => Backward_State (A, W, After, Time - 1);
end BWT_Induced.Suffixes.Fast.Scans;
