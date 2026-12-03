with Diff_Increasing;
with Sequence_Diffs.Anchors;
with Sequence_Diffs.Distances.Shortest_Scripts;

generic
   with package Anchors is new Sequence_Diffs.Anchors (<>);
   with package Shortest is new Sequence_Diffs.Distances.Shortest_Scripts (<>);
package Sequence_Diffs.Distances.Readable with SPARK_Mode, Pure is
   subtype Pairing is Diff_Increasing.Numbers;
   subtype Style is Anchors.Style;

   function Region (A, B : Sequence; X, Y, I, J : Count) return Boolean
   is (In_Range (A, B)
       and then A'First = 1
       and then B'First = 1
       and then I in X .. A'Length
       and then J in Y .. B'Length);

   function Ordered
     (A, B : Sequence; X, Y, I, J : Count; Map : Pairing) return Boolean
   is (Region (A, B, X, Y, I, J)
       and then Map'First = X + 1
       and then Map'Last = I
       and then (for all U in Map'Range =>
                   (if Map (U) /= 0
                    then
                      Map (U) in Y + 1 .. J
                      and then A (U) = B (Map (U))
                      and then (for all V in Map'First .. U - 1 =>
                                  Map (V) < Map (U)))));

   function Kept (Map : Pairing) return Natural
   is (if Map'Length = 0
       then 0
       else
         Kept (Map (Map'First .. Map'Last - 1))
         + Boolean'Pos (Map (Map'Last) > 0))
   with
     Ghost,
     Post               => Kept'Result <= Map'Length,
     Subprogram_Variant => (Decreases => Map'Length);

   --  The target position paired with U under the recursive anchor policy,
   --  or zero when U is deleted. The model follows one source position
   --  through the gaps between anchors.
   function Target
     (A, B : Sequence; X, Y, I, J : Count; Method : Style; U : Positive)
      return Natural
   with
     Ghost,
     Pre                => Region (A, B, X, Y, I, J) and then U in X + 1 .. I,
     Subprogram_Variant => (Decreases => I - X, Decreases => 1);

   --  Recursively retain the selected anchors. Anchorless gaps have optimum
   --  insertion/deletion cost, and every committed pair is replayable.
   function Conforms
     (A, B : Sequence; X, Y, I, J : Count; Method : Style; Map : Pairing)
      return Boolean
   is (for all U in Map'Range =>
         Map (U) = Target (A, B, X, Y, I, J, Method, U))
   with
     Ghost,
     Pre    =>
       Region (A, B, X, Y, I, J)
       and then Map'First = X + 1
       and then Map'Last = I,
     Global => null;

   procedure Match (A, B : Sequence; Method : Style; Map : out Pairing)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then A'First = 1
       and then B'First = 1
       and then Map'First = 1
       and then Map'Last = A'Length,
     Post   =>
       Ordered (A, B, 0, 0, A'Length, B'Length, Map)
       and then Conforms (A, B, 0, 0, A'Length, B'Length, Method, Map);

   function Agrees
     (A, B : Sequence; Method : Style; L : Matches) return Boolean
   is ((for all P of L =>
          P.Y = Target (A, B, 0, 0, A'Length, B'Length, Method, P.X))
       and then (for all U in A'Range =>
                   (if Target (A, B, 0, 0, A'Length, B'Length, Method, U) > 0
                    then (for some P of L => P.X = U))))
   with
     Ghost,
     Pre =>
       In_Range (A, B)
       and then A'First = 1
       and then B'First = 1
       and then Common (A, B, L, 0, 0, A'Length, B'Length);

   function Chosen_Matches (A, B : Sequence; Method : Style) return Matches
   with
     Pre  => In_Range (A, B) and then A'First = 1 and then B'First = 1,
     Post =>
       Chosen_Matches'Result'First = 1
       and then Chosen_Matches'Result'Length
                <= Natural'Min (A'Length, B'Length)
       and then Common (A, B, Chosen_Matches'Result, 0, 0, A'Length, B'Length)
       and then Agrees (A, B, Method, Chosen_Matches'Result);

   procedure Diff
     (A, B : Sequence; Method : Style; S : out Script; Last : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then A'First = 1
       and then B'First = 1
       and then S'First = 1
       and then S'Length = A'Length + B'Length,
     Post   =>
       Last <= S'Length
       and then Describes (A, B, S (1 .. Last))
       and then Apply (S (1 .. Last), A) = B
       and then Retains (S (1 .. Last), Chosen_Matches (A, B, Method))
       and then Edit_Cost (S (1 .. Last))
                = A'Length
                  + B'Length
                  - 2 * Chosen_Matches (A, B, Method)'Length;
end Sequence_Diffs.Distances.Readable;
