with BWT.Doubling;
with BWT.Permutations;
with BWT.Ranks;
with BWT.Rotations;
with BWT.Sorting;

package body BWT_Induced.Emission
  with SPARK_Mode
is
   use BWT;
   use type BWT.Ranks.Mapping;

   function Mapping_Of (SA : Numbers) return BWT.Ranks.Mapping
   with
     Ghost,
     Pre  => Permutation (SA),
     Post =>
       Mapping_Of'Result'First = 1
       and then Mapping_Of'Result'Length = SA'Length
       and then BWT.Ranks.Permutation (Mapping_Of'Result)
       and then (for all I in SA'Range => Mapping_Of'Result (I) = SA (I));

   function Mapping_Of (SA : Numbers) return BWT.Ranks.Mapping is
      Map : BWT.Ranks.Mapping (1 .. SA'Length)
      with Relaxed_Initialization;
   begin
      for I in Map'Range loop
         Map (I) := SA (I);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Map (J)'Initialized and then Map (J) = SA (J));
      end loop;
      pragma Assert (Map'Initialized);
      return Map;
   end Mapping_Of;

   procedure Preceding (S : String; Ends : Numbers; Rows : Table; P : Positive)
   with
     Ghost,
     Pre  =>
       Supported (S)
       and then Lyndon_Factorization (S, Rows)
       and then Factors.Matches (Ends, Rows)
       and then P in S'Range,
     Post =>
       (if Ends (P) /= 0 then Ends (P) else P - 1) in S'Range
       and then S (if Ends (P) /= 0 then Ends (P) else P - 1)
                = Letter (S, Rows (P), Rows (P).Length - 1);

   procedure Preceding (S : String; Ends : Numbers; Rows : Table; P : Positive)
   is
      R : constant Rotation := Rows (P);
   begin
      if R.Offset = 0 then
         BWT.Rotations.Letter_Direct (S, R, R.Length - 1);
      else
         BWT.Rotations.Letter_Wrap (S, R, R.Length - 1);
      end if;
   end Preceding;

   procedure Transfer_Order (S : String; SA : Numbers; F, Rows : Table)
   with
     Ghost,
     Pre  =>
       Supported (S)
       and then Permutation (SA)
       and then Well_Formed (S, F)
       and then Well_Formed (S, Rows)
       and then F'First = 1
       and then F'Length = SA'Length
       and then Rows'First = 1
       and then Rows'Length = SA'Length
       and then (for all I in SA'Range => Rows (I) = F (SA (I)))
       and then (for all I in SA'Range =>
                   (for all J in I .. SA'Last =>
                      Key_LE (S, F (SA (I)), F (SA (J)), Later_First))),
     Post => Sorted (S, Rows, Later_First);

   procedure Transfer_Order (S : String; SA : Numbers; F, Rows : Table)
   is null;

   function Finish (S : String; Ends, SA : Numbers) return String is
      F       : constant Table := BWT.Bijective.Factor_Rotations (S)
      with Ghost;
      Map     : constant BWT.Ranks.Mapping := Mapping_Of (SA)
      with Ghost;
      Inverse : constant BWT.Ranks.Mapping := BWT.Permutations.Inverse (Map)
      with Ghost;
      Rows    : constant Table := BWT.Doubling.Rows_Of (F, Map)
      with Ghost;
      Result  : String (1 .. S'Length)
      with Relaxed_Initialization;
   begin
      if S'Length = 0 then
         return "";
      end if;
      for I in SA'Range loop
         pragma Assert (F (I) = Rows (Inverse (I)));
         pragma
           Loop_Invariant
             (for all J in F'First .. I => F (J) = Rows (Inverse (J)));
      end loop;
      pragma Assert (Well_Formed (S, Rows));
      pragma Assert (Distinct (Rows));
      pragma Assert (Same_Rows (Rows, F));
      Transfer_Order (S, SA, F, Rows);
      --  Still an open model-interface obligation: the public ghost wrapper
      --  has a cyclic-factorization contract, while Factor_Rotations exposes
      --  the finite-word characterization used by Factors.Ends_Of. Its body
      --  is not visible here. Do not assume this identity to close the proof.
      pragma Assert (F = Lyndon_Factors (S));
      pragma Assert (Same_Rows (F, Lyndon_Factors (S)));
      BWT.Sorting.Same_Rows_Trans (Rows, F, Lyndon_Factors (S));
      Bijective_Rows_Unique (S, Rows);
      for I in Result'Range loop
         declare
            P : constant Positive := SA (I);
         begin
            Preceding (S, Ends, F, P);
            Result (I) := S (if Ends (P) /= 0 then Ends (P) else P - 1);
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Result (J)'Initialized
                and then Result (J)
                         = Letter
                             (S,
                              Bijective_Rows (S) (J),
                              Bijective_Rows (S) (J).Length - 1));
      end loop;
      pragma Assert (Result'Initialized);
      return Result;
   end Finish;
end BWT_Induced.Emission;
