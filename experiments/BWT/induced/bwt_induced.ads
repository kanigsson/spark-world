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
   --  Text starts with a unique least symbol. Sort its single Lyndon factor.
   procedure Sort_Marked (Text : Numbers; Alphabet : Positive; SA : out Numbers)
   with
     Pre => Text'First = 1 and then Text'Length in 1 .. BWT.Max_Length
       and then SA'First = 1 and then SA'Length = Text'Length
       and then Alphabet <= BWT.Max_Length and then Text (1) = 0
       and then (for all P in 2 .. Text'Last => Text (P) in 1 .. Alphabet - 1),
     Post => Permutation (SA) and then SA (1) = 1;
end BWT_Induced;
