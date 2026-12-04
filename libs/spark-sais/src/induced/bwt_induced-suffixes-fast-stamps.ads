with BWT_Induced.Suffixes.Fast.Schedule;

--  Track the last source that wrote to a letter before the current scan
--  step. Its fragment class is the stamp kept by the executable sorter.

private package BWT_Induced.Suffixes.Fast.Stamps
  with SPARK_Mode, Ghost
is
   package S renames Fast.Schedule;

   function Extend
     (Previous, New_Source : Natural; Forward : Boolean) return Natural
   is (if Forward
       then Natural'Max (Previous, New_Source)
       elsif Previous = 0
       then New_Source
       else Natural'Min (Previous, New_Source));

   function Prior
     (A : S.Insertions; C : Positive; Forward : Boolean; Time, N : Natural)
      return Natural
   is (if N = 0
       then 0
       elsif S.Seen (A (N), C, Forward, Time)
       then Extend (Prior (A, C, Forward, Time, N - 1), A (N).Source, Forward)
       else Prior (A, C, Forward, Time, N - 1))
   with
     Pre                => A'First = 1 and then N <= A'Last,
     Post               =>
       (if Forward
        then Prior'Result = 0 or else Prior'Result < Time
        else Prior'Result = 0 or else Prior'Result > Time),
     Subprogram_Variant => (Decreases => N);

   procedure Ticked
     (A : S.Insertions; Forward : Boolean; Time, R : Natural; C : Positive)
   with
     Pre  =>
       S.Ordered (A)
       and then Time <= BWT.Max_Length
       and then (Forward or else Time > 0)
       and then R <= A'Last
       and then (for all J in A'Range =>
                   ((A (J).Forward = Forward and then A (J).Source = Time)
                    = (J = R))),
     Post =>
       Prior (A, C, Forward, S.Next_Time (Time, Forward), A'Last)
       = (if R > 0 and then A (R).Letter = C
          then Time
          else Prior (A, C, Forward, Time, A'Last));

   function Neighbor (A : S.Insertions; R : Positive) return Natural
   is (if A (R).Forward
       then
         (if R > 1
            and then A (R - 1).Forward
            and then A (R - 1).Letter = A (R).Letter
          then R - 1
          else 0)
       else
         (if R < A'Last
            and then not A (R + 1).Forward
            and then A (R + 1).Letter = A (R).Letter
          then R + 1
          else 0))
   with
     Pre  =>
       A'First = 1 and then A'Last < BWT.Max_Length and then R in A'Range,
     Post => Neighbor'Result in 0 .. A'Last;

   procedure At_Neighbor (A : S.Insertions; R : Positive)
   with
     Pre  => S.Ordered (A) and then R in A'Range,
     Post =>
       Prior (A, A (R).Letter, A (R).Forward, A (R).Source, A'Last)
       = (if Neighbor (A, R) = 0 then 0 else A (Neighbor (A, R)).Source);
end BWT_Induced.Suffixes.Fast.Stamps;
