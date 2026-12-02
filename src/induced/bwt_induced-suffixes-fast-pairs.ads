--  Stable association of each key with its suffix position while sorting a group.

private package BWT_Induced.Suffixes.Fast.Pairs
  with SPARK_Mode
is
   function Distinct (A : Slots) return Boolean
   is (for all I in A'Range =>
         (for all J in I + 1 .. A'Last => A (I) /= A (J)))
   with Ghost, Pre => A'Last < Integer'Last;

   function Ascending (K : Slots; Lo, Hi : Integer) return Boolean
   is (for all I in Lo .. Hi => (for all J in I .. Hi => K (I) <= K (J)))
   with Ghost, Pre => Lo >= K'First and then Hi <= K'Last;

   procedure Same_Order (Before, After : Slots; Lo, Hi : Integer)
   with
     Ghost,
     Pre  =>
       Lo >= Before'First
       and then Hi <= Before'Last
       and then Lo >= After'First
       and then Hi <= After'Last
       and then Ascending (Before, Lo, Hi)
       and then (for all X in Lo .. Hi => Before (X) = After (X)),
     Post => Ascending (After, Lo, Hi);

   procedure Sort (A, K : in out Slots)
   with
     Always_Terminates,
     Pre  =>
       A'First = K'First
       and then A'Last = K'Last
       and then A'Last < BWT.Max_Length
       and then A'Length > 0
       and then Distinct (A),
     Post =>
       Distinct (A)
       and then Ascending (K, K'First, K'Last)
       and then (for all I in A'Range =>
                   (for some J in A'Range =>
                      A (I) = A'Old (J) and then K (I) = K'Old (J)))
       and then (for all I in A'Range =>
                   (for some J in A'Range =>
                      A'Old (I) = A (J) and then K'Old (I) = K (J)));
end BWT_Induced.Suffixes.Fast.Pairs;
