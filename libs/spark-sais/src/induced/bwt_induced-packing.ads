with BWT_Induced.Factors;

private package BWT_Induced.Packing
  with SPARK_Mode
is
   function Count (Names : Numbers; K : Natural) return Natural
   is (if K = 0
       then 0
       else Count (Names, K - 1) + Boolean'Pos (Names (K) /= 0))
   with
     Ghost,
     Pre                => Names'First = 1 and then K <= Names'Length,
     Post               => Count'Result <= K,
     Subprogram_Variant => (Decreases => K);

   procedure Count_Seeds (Names, SA : Numbers; M : Natural)
   with
     Ghost,
     Pre  =>
       Names'First = 1
       and then SA'First = 1
       and then Names'Length = SA'Length
       and then M <= SA'Length
       and then SA'Length <= BWT.Max_Length
       and then (for all I in 1 .. M =>
                   SA (I) in Names'Range and then Names (SA (I)) /= 0)
       and then (for all I in 1 .. M =>
                   (for all J in 1 .. M => (if I /= J then SA (I) /= SA (J))))
       and then (for all P in Names'Range =>
                   (if Names (P) /= 0
                    then (for some I in 1 .. M => SA (I) = P))),
     Post => Count (Names, Names'Length) = M;

   -- Open factor at Start. Completed ranges are closed and followed by a
   -- factor start, whose end is zero until its last position is known.
   function Partial_Shape (E : Numbers; Start, Used : Natural) return Boolean
   is (E'First = 1
       and then Used <= E'Length
       and then (if Used = 0 then Start = 1 else Start in 1 .. Used)
       and then (if Start > 1 then E (1) > 0)
       and then (for all I in 1 .. Start - 1 =>
                   (if E (I) > 0
                    then
                      E (I) in I .. Start - 1
                      and then (for all J in I + 1 .. E (I) => E (J) = 0)
                      and then (if E (I) + 1 < Start then E (E (I) + 1) > 0)))
       and then (for all I in Start .. E'Last => E (I) = 0))
   with Ghost, Pre => E'First = 1 and then E'Length <= BWT.Max_Length;

   procedure Pack
     (Names, Ends : Numbers; M, Labels : Positive; D, E, Pos : out Numbers)
   with
     Relaxed_Initialization => (D, Pos),
     Pre                    =>
       Factors.Shape (Ends)
       and then Names'First = 1
       and then Names'Length = Ends'Length
       and then M = Count (Names, Names'Length)
       and then (for all V of Names => V <= Labels)
       and then (for all P in Names'Range =>
                   (if Names (P) > 0
                      and then (for all Q in 1 .. P - 1 => Names (Q) = 0)
                    then Ends (P) > 0))
       and then D'First = 1
       and then D'Length = M
       and then E'First = 1
       and then E'Length = M
       and then Pos'First = 1
       and then Pos'Length = M,
     Post                   =>
       D'Initialized
       and then Pos'Initialized
       and then Factors.Shape (E)
       and then (for all I in 1 .. M =>
                   Pos (I) in Names'Range
                   and then Names (Pos (I)) in 1 .. Labels
                   and then D (I) = Names (Pos (I)) - 1
                   and then D (I) < Labels)
       and then (for all I in 1 .. M => (E (I) > 0) = (Ends (Pos (I)) > 0))
       and then (for all I in 2 .. M => Pos (I - 1) < Pos (I))
       and then (for all P in Names'Range =>
                   (if Names (P) /= 0
                    then
                      Count (Names, P) in 1 .. M
                      and then Pos (Count (Names, P)) = P));
   procedure Original_Heads (Names, Ends : Numbers; Rows : BWT.Table)
   with
     Ghost,
     Pre  =>
       Names'First = 1
       and then Factors.Layout (Rows, Names'Length)
       and then Factors.Matches (Ends, Rows)
       and then Ends'Length = Names'Length
       and then (for all F in Ends'Range =>
                   (if Ends (F) > F then Names (F) > 0)),
     Post =>
       (for all P in Names'Range =>
          (if Names (P) > 0
           then
             Names (Rows (P).First) > 0
             and then (if (for all Q in 1 .. P - 1 => Names (Q) = 0)
                       then Ends (P) > 0)));

   procedure Mapped_Rows (Names, Ends, E, Pos : Numbers; Rows : BWT.Table)
   with
     Ghost,
     Pre  =>
       Factors.Layout (Rows, Names'Length)
       and then Factors.Matches (Ends, Rows)
       and then Names'First = 1
       and then Ends'Length = Names'Length
       and then Factors.Shape (E)
       and then Pos'First = 1
       and then E'Length = Pos'Length
       and then (for all I in Pos'Range =>
                   Pos (I) in Names'Range
                   and then Names (Pos (I)) > 0
                   and then (E (I) > 0) = (Ends (Pos (I)) > 0))
       and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I))
       and then (for all P in Names'Range =>
                   (if Names (P) > 0
                    then
                      Names (Rows (P).First) > 0
                      and then Count (Names, P) in Pos'Range
                      and then Pos (Count (Names, P)) = P)),
     Post =>
       (for all I in Pos'Range =>
          (if E (I) > 0
           then
             Rows (Pos (I)).Offset = 0
             and then (for all J in I .. E (I) =>
                         Rows (Pos (J)).First = Pos (I))));

   procedure Block_Extents
     (Lengths, Names, Ends, Pos : Numbers; Rows : BWT.Table)
   with
     Ghost,
     Pre  =>
       Names'First = 1
       and then Lengths'First = 1
       and then Pos'First = 1
       and then Lengths'Length = Names'Length
       and then Ends'Length = Names'Length
       and then Factors.Layout (Rows, Names'Length)
       and then Factors.Matches (Ends, Rows)
       and then (for all I in Pos'Range =>
                   Pos (I) in Names'Range and then Names (Pos (I)) > 0)
       and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I))
       and then (for all P in Names'Range =>
                   (Names (P) = 0) = (Lengths (P) = 0)
                   and then (if Names (P) > 0
                             then
                               Count (Names, P) in Pos'Range
                               and then Pos (Count (Names, P)) = P
                               and then Lengths (P)
                                        <= Ends (Rows (P).First) - P + 1
                               and then (for all J in
                                           P + 1 .. P + Lengths (P) - 1 =>
                                           Lengths (J) = 0)
                               and then (if P + Lengths (P)
                                           <= Ends (Rows (P).First)
                                         then Lengths (P + Lengths (P)) > 0))),
     Post =>
       (for all I in Pos'Range =>
          Lengths (Pos (I))
          = (if I < Pos'Last
               and then Rows (Pos (I + 1)).First = Rows (Pos (I)).First
             then Pos (I + 1) - Pos (I)
             else Rows (Pos (I)).Length - Rows (Pos (I)).Offset));

end BWT_Induced.Packing;
