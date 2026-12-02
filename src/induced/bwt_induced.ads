with BWT;

--  Experimental circular induced sorter. The complete encoding contract is proved.
--  The public BWT API
--  does not use this prototype.

package BWT_Induced
  with SPARK_Mode
is
   function Encode (S : String) return String
   with
     Pre  => BWT.Supported (S),
     Post =>
       Encode'Result'First = 1
       and then Encode'Result'Length = S'Length
       and then BWT.Is_Bijective_BWT (S, Encode'Result);
private
   type Numbers is array (Positive range <>) of Natural;

   --  Zero denotes an empty slot; occupied slots name distinct positions.
   function Partial_Permutation (SA : Numbers) return Boolean
   is (SA'First = 1
       and then SA'Length <= BWT.Max_Length
       and then (for all P of SA => P in 0 .. SA'Length)
       and then (for all I in SA'Range =>
                   (for all J in SA'Range =>
                      (if I /= J and then SA (I) > 0 then SA (I) /= SA (J)))))
   with Ghost;

   function Permutation (SA : Numbers) return Boolean
   is (SA'First = 1
       and then SA'Length <= BWT.Max_Length
       and then (for all P of SA => P in SA'Range)
       and then (for all I in SA'Range =>
                   (for all J in SA'Range =>
                      (if I /= J then SA (I) /= SA (J)))))
   with Ghost;
   function End_Key (Text : Numbers; P : Positive) return Natural
   is (if P in Text'Range then Text (P) else 0)
   with Ghost;

   function Finite_Common
     (Text : Numbers; A, B : Positive; K : Natural) return Boolean
   is (K = 0
       or else (K <= Text'Last - Positive'Max (A, B) + 1
                and then Finite_Common (Text, A, B, K - 1)
                and then Text (A + (K - 1)) = Text (B + (K - 1))))
   with
     Ghost,
     Pre                =>
       Text'First = 1
       and then Text'Length <= BWT.Max_Length
       and then A in Text'Range
       and then B in Text'Range,
     Subprogram_Variant => (Decreases => K);

   function Finite_LE (Text : Numbers; A, B : Positive) return Boolean
   is (for all K in 0 .. Text'Last - Positive'Max (A, B) + 1 =>
         (if Finite_Common (Text, A, B, K)
          then End_Key (Text, A + K) <= End_Key (Text, B + K)))
   with
     Ghost,
     Pre      =>
       Text'First = 1
       and then Text'Length <= BWT.Max_Length
       and then A in Text'Range
       and then B in Text'Range,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   --  Text starts with a unique least symbol. Sort its single Lyndon factor.
   procedure Sort_Marked
     (Text : Numbers; Alphabet : Positive; SA : out Numbers)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length in 1 .. BWT.Max_Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Alphabet <= BWT.Max_Length
       and then Text (1) = 0
       and then (for all P in 2 .. Text'Last => Text (P) in 1 .. Alphabet - 1),
     Post =>
       Permutation (SA)
       and then SA (1) = 1
       and then (for all I in 2 .. SA'Last =>
                   (for all J in I + 1 .. SA'Last =>
                      Finite_LE (Text, SA (I), SA (J))));
end BWT_Induced;
