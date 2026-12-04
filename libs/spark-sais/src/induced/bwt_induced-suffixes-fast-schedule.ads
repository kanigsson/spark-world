private package BWT_Induced.Suffixes.Fast.Schedule
  with SPARK_Mode, Ghost
is
   type Insertion is record
      Letter  : Positive;
      Forward : Boolean;
      Source  : Natural;
   end record;
   type Insertions is array (Positive range <>) of Insertion;

   function In_Order (X, Y : Insertion) return Boolean
   is (X.Letter <= Y.Letter
       and then (if X.Letter = Y.Letter
                 then
                   (if X.Forward = Y.Forward
                    then X.Source < Y.Source
                    else X.Forward)))
   with Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Ordered (A : Insertions) return Boolean
   is (A'First = 1
       and then A'Last in 0 .. BWT.Max_Length - 1
       and then (for all V of A => V.Source <= BWT.Max_Length)
       and then (for all I in A'Range =>
                   (for all J in I + 1 .. A'Last => In_Order (A (I), A (J)))));

   function Bucket
     (A : Insertions; C : Positive; Lo, Hi : Natural) return Boolean
   is (Lo <= Hi
       and then Hi <= A'Last
       and then (for all R in A'Range =>
                   ((R in Lo + 1 .. Hi) = (A (R).Letter = C))))
   with Pre => A'First = 1 and then A'Last in 0 .. BWT.Max_Length - 1;

   function Seen
     (V : Insertion; C : Positive; Forward : Boolean; Time : Natural)
      return Boolean
   is (V.Letter = C
       and then V.Forward = Forward
       and then (if Forward then V.Source < Time else V.Source > Time));

   function Count
     (A : Insertions; C : Positive; Forward : Boolean; Time, N : Natural)
      return Natural
   is (if N = 0
       then 0
       else
         Count (A, C, Forward, Time, N - 1)
         + Boolean'Pos (Seen (A (N), C, Forward, Time)))
   with
     Pre                =>
       A'First = 1 and then A'Last < BWT.Max_Length and then N <= A'Last,
     Post               => Count'Result <= N,
     Subprogram_Variant => (Decreases => N);

   --  At the instant the successor is read, every earlier insertion in its
   --  bucket has happened, so the mutable cursor points at the final row.
   procedure Destination (A : Insertions; R : Positive; Lo, Hi : Natural)
   with
     Pre  =>
       Ordered (A)
       and then R in A'Range
       and then Bucket (A, A (R).Letter, Lo, Hi),
     Post =>
       (if A (R).Forward
        then Lo + 1 + Count (A, A (R).Letter, True, A (R).Source, A'Last) = R
        else Hi - Count (A, A (R).Letter, False, A (R).Source, A'Last) = R);

   function Next_Time (Time : Natural; Forward : Boolean) return Integer
   is (if Forward then Time + 1 else Time - 1)
   with Pre => Time <= BWT.Max_Length;

   procedure Tick
     (A : Insertions; Forward : Boolean; Time, R : Natural; C : Positive)
   with
     Pre  =>
       A'First = 1
       and then A'Last in 0 .. BWT.Max_Length - 1
       and then Time <= BWT.Max_Length
       and then (Forward or else Time >= 1)
       and then R <= A'Last
       and then (for all J in A'Range =>
                   ((A (J).Forward = Forward and then A (J).Source = Time)
                    = (J = R))),
     Post =>
       Count (A, C, Forward, Next_Time (Time, Forward), A'Last)
       = Count (A, C, Forward, Time, A'Last)
         + Boolean'Pos (R /= 0 and then A (R).Letter = C);
end BWT_Induced.Suffixes.Fast.Schedule;
