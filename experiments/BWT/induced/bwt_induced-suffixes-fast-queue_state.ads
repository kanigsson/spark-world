with BWT_Induced.Suffixes.Fast.Schedule;
with BWT_Induced.Suffixes.Fast.Scans;

--  Only rows already produced or preplaced have to be initialized.
--  The two queues occupy slices of the same partially filled suffix array.

private package BWT_Induced.Suffixes.Fast.Queue_State
  with SPARK_Mode, Ghost
is
   package S renames Fast.Schedule;

   function Visible
     (Item : S.Insertion; Forward, Preplaced : Boolean; T : Natural)
      return Boolean
   is (if Item.Forward /= Forward
       then Preplaced
       elsif Forward
       then Item.Source < T
       else Item.Source > T);

   function Ready
     (A                  : S.Insertions;
      Words, SA          : Slots;
      Offset             : Natural;
      Forward, Preplaced : Boolean;
      T                  : Natural) return Boolean
   is (A'First = 1
       and then A'Last in 0 .. BWT.Max_Length - 1
       and then Words'First = 1
       and then Words'Last = A'Last
       and then SA'First = 1
       and then SA'Last in 1 .. BWT.Max_Length - 1
       and then Offset <= SA'Last - A'Last
       and then (for all R in A'Range =>
                   (if Visible (A (R), Forward, Preplaced, T)
                    then
                      SA (Offset + R)'Initialized
                      and then SA (Offset + R) = Words (R))))
   with Relaxed_Initialization => SA;

   function Changed
     (Before, After : Slots; At_Row : Positive; Word : Integer) return Boolean
   is (Before'First = 1
       and then After'First = 1
       and then After'Last = Before'Last
       and then At_Row in Before'Range
       and then After (At_Row)'Initialized
       and then After (At_Row) = Word
       and then (for all R in Before'Range =>
                   (if Before (R)'Initialized and then R /= At_Row
                    then
                      After (R)'Initialized and then After (R) = Before (R))))
   with Relaxed_Initialization => (Before, After);

   procedure Advance
     (A                    : S.Insertions;
      Words, Before, After : Slots;
      Offset               : Natural;
      Forward, Preplaced   : Boolean;
      T, Local             : Natural;
      At_Row               : Positive;
      Word                 : Integer)
   with
     Relaxed_Initialization => (Before, After),
     Pre                    =>
       Ready (A, Words, Before, Offset, Forward, Preplaced, T)
       and then T <= BWT.Max_Length
       and then (Forward or else T >= 1)
       and then Fast.Scans.Single_Write (A, Forward, T, Local)
       and then Changed (Before, After, At_Row, Word)
       and then (if Local = 0
                 then At_Row not in Offset + 1 .. Offset + A'Last
                 else At_Row = Offset + Local and then Words (Local) = Word),
     Post                   =>
       Ready
         (A,
          Words,
          After,
          Offset,
          Forward,
          Preplaced,
          S.Next_Time (T, Forward));
end BWT_Induced.Suffixes.Fast.Queue_State;
