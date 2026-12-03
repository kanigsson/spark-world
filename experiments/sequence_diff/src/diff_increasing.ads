package Diff_Increasing
  with SPARK_Mode, Pure
is
   type Numbers is array (Positive range <>) of Natural;
   function Increasing (Values, Chosen : Numbers) return Boolean
   is (for all K in Chosen'Range =>
         Chosen (K) in Values'Range
         and then (if K > Chosen'First
                   then
                     Chosen (K - 1) in Values'Range
                     and then Chosen (K - 1) < Chosen (K)
                     and then Values (Chosen (K - 1)) < Values (Chosen (K))));

   --  A strictly increasing chain visits strictly increasing pile numbers.
   --  Bounding every pile by Last therefore excludes every longer chain.
   function Covers (Values, Pile : Numbers; Last : Natural) return Boolean
   is (Values'First = Pile'First
       and then Values'Last = Pile'Last
       and then (for all I in Values'Range =>
                   Pile (I) in 1 .. Last
                   and then (for all J in Values'First .. I - 1 =>
                               (if Values (J) < Values (I)
                                then Pile (J) < Pile (I)))));

   procedure Longest
     (Values : Numbers; Chosen, Pile : out Numbers; Last : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Values'First = 1
       and then Values'Last in 0 .. Natural'Last / 2
       and then Chosen'First = 1
       and then Pile'First = 1
       and then Chosen'Last = Values'Last
       and then Pile'Last = Values'Last,
     Post   =>
       Last <= Values'Length
       and then Increasing (Values, Chosen (1 .. Last))
       and then Covers (Values, Pile, Last);

   procedure Lemma_Longest
     (Values, Pile, Alternative : Numbers; Last : Natural)
   with
     Ghost,
     Pre  =>
       Covers (Values, Pile, Last) and then Increasing (Values, Alternative),
     Post => Alternative'Length <= Last;
end Diff_Increasing;
