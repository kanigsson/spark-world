with Spark_Diffs; use Spark_Diffs;

package Diff_Hunks
  with SPARK_Mode, Always_Terminates
is
   type Mask is array (Positive range <>) of Boolean;
   type Hunk is record
      First, Last : Natural := 0;
   end record;
   type Hunks is array (Positive range <>) of Hunk;

   function Selected
     (S : Script; I : Positive; Context : Natural) return Boolean
   is (for some J in S'Range =>
         S (J).Kind /= Keep
         and then Natural'Max (I, J) - Natural'Min (I, J) <= Context)
   with Ghost, Pre => I in S'Range;

   procedure Mark (S : Script; Context : Natural; Visible : out Mask)
   with
     Pre  =>
       S'First = 1
       and then S'Last in 0 .. 2 * Max_Length
       and then Visible'First = 1
       and then Visible'Last = S'Last,
     Post => (for all I in S'Range => Visible (I) = Selected (S, I, Context));

   function Covers (Visible : Mask; H : Hunks) return Boolean
   is (Visible'First = 1
       and then Visible'Length <= 2 * Max_Length
       and then H'First = 1
       and then H'Length <= Visible'Length
       and then (for all K in H'Range =>
                   H (K).First in Visible'Range
                   and then H (K).Last in H (K).First .. Visible'Last
                   and then (for all I in H (K).First .. H (K).Last =>
                               Visible (I))
                   and then (H (K).First = 1
                             or else not Visible (H (K).First - 1))
                   and then (H (K).Last = Visible'Last
                             or else not Visible (H (K).Last + 1))
                   and then (if K > 1 then H (K - 1).Last < H (K).First - 1))
       and then (for all I in Visible'Range =>
                   Visible (I)
                   = (for some K in H'Range =>
                        I in H (K).First .. H (K).Last)))
   with Ghost;

   --  Maximal contiguous runs, in order, with neither lost nor repeated rows.
   procedure Group (Visible : Mask; H : out Hunks; Last : out Natural)
   with
     Pre  =>
       Visible'First = 1
       and then Visible'Length <= 2 * Max_Length
       and then H'First = 1
       and then H'Length = Visible'Length,
     Post => Last <= H'Length and then Covers (Visible, H (1 .. Last));
end Diff_Hunks;
