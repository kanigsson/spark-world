with Sequence_Diffs.Classes;

generic
   with package Classes is new Sequence_Diffs.Classes (<>);
package Sequence_Diffs.Anchors with SPARK_Mode, Pure is
   type Style is (Patience, Histogram);
   Max_Occurrences : constant := 64;

   --  Text stores both halves consecutively, with the target after N.
   function Fits (Text : Sequence; N : Count) return Boolean
   is (Text'First = 1 and then Text'Last in N .. N + Max_Length);

   function Frequency
     (Text : Sequence; Lo, Hi : Natural; Key : Symbol) return Natural
   is (if Lo = Hi
       then 0
       else Frequency (Text, Lo, Hi - 1, Key) + Boolean'Pos (Text (Hi) = Key))
   with
     Ghost,
     Pre                =>
       Text'First = 1 and then Lo <= Hi and then Hi <= Text'Length,
     Post               => Frequency'Result <= Hi - Lo,
     Subprogram_Variant => (Decreases => Hi);

   function Unique_Pair
     (Text : Sequence; N : Count; P : Matched_Pair) return Boolean
   is (P.X <= N
       and then P.Y <= Text'Length - N
       and then Text (P.X) = Text (N + P.Y)
       and then Frequency (Text, 0, N, Text (P.X)) = 1
       and then Frequency (Text, N, Text'Length, Text (P.X)) = 1)
   with Ghost, Pre => Fits (Text, N);

   function Chain (Text : Sequence; N : Count; List : Matches) return Boolean
   is ((for all K in List'Range =>
          List (K).X <= N
          and then List (K).Y <= Text'Length - N
          and then Text (List (K).X) = Text (N + List (K).Y)
          and then (if K > List'First
                    then
                      List (K - 1).X < List (K).X
                      and then List (K - 1).Y < List (K).Y)))
   with Ghost, Pre => Fits (Text, N);

   function Rare (Text : Sequence; N : Count; Y : Natural) return Boolean
   is (Y in N + 1 .. Text'Last
       and then Frequency (Text, 0, N, Text (Y)) in 1 .. Max_Occurrences
       and then (for all J in N + 1 .. Text'Last =>
                   (if Frequency (Text, 0, N, Text (J)) > 0
                    then
                      Frequency (Text, 0, N, Text (Y))
                      <= Frequency (Text, 0, N, Text (J))
                      and then (if J < Y
                                then
                                  Frequency (Text, 0, N, Text (Y))
                                  < Frequency (Text, 0, N, Text (J))))))
   with Ghost, Pre => Fits (Text, N);

   function Span_Length
     (Text : Sequence; N : Count; X, Y : Positive) return Positive
   with
     Ghost,
     Pre =>
       Fits (Text, N)
       and then X <= N
       and then Y in N + 1 .. Text'Last
       and then Text (X) = Text (Y);

   function Histogram_Choice
     (Text : Sequence; N : Count; List : Matches) return Boolean
   is (if List'Length = 0
       then
         (for all J in N + 1 .. Text'Last =>
            Frequency (Text, 0, N, Text (J)) not in 1 .. Max_Occurrences)
       else
         (for some K in List'Range =>
            List (K).Y <= Text'Length - N
            and then Rare (Text, N, N + List (K).Y)
            and then (for all I in 1 .. N =>
                        (if Text (I) = Text (N + List (K).Y)
                         then
                           Span_Length (Text, N, I, N + List (K).Y)
                           <= List'Length))))
   with Ghost, Pre => Fits (Text, N);

   function Patience_Length (Text : Sequence; N : Count) return Natural
   with Ghost, Pre => Fits (Text, N);

   function Plan (Text : Sequence; N : Count; Method : Style) return Matches
   with
     Global => null,
     Pre    => Fits (Text, N),
     Post   =>
       Plan'Result'First = 1
       and then Plan'Result'Last = Plan'Result'Length
       and then Plan'Result'Length <= Natural'Min (N, Text'Length - N)
       and then Chain (Text, N, Plan'Result)
       and then (if Method = Patience
                 then
                   Plan'Result'Length = Patience_Length (Text, N)
                   and then (for all P of Plan'Result =>
                               Unique_Pair (Text, N, P))
                 else
                   Histogram_Choice (Text, N, Plan'Result)
                   and then (for all K in 2 .. Plan'Result'Last =>
                               Plan'Result (K).X = Plan'Result (K - 1).X + 1
                               and then Plan'Result (K).Y
                                        = Plan'Result (K - 1).Y + 1));

   --  Every ordered chain of unique common pairs competes, regardless of
   --  which longest chain the implementation picked on ties.
   procedure Lemma_Patience (Text : Sequence; N : Count; Alternative : Matches)
   with
     Ghost,
     Pre  =>
       Fits (Text, N)
       and then Chain (Text, N, Alternative)
       and then (for all P of Alternative => Unique_Pair (Text, N, P)),
     Post => Alternative'Length <= Plan (Text, N, Patience)'Length;
end Sequence_Diffs.Anchors;
