with Fast_Strings.Maps;

--  ASCII case-insensitive operations on byte strings. Bytes outside
--  A .. Z compare literally. Original slice bounds do not affect keys.

package Fast_Strings.Caseless
  with Pure, SPARK_Mode, Always_Terminates
is
   function Lower (C : Character) return Character
   is (if C in 'A' .. 'Z' then Character'Val (Character'Pos (C) + 32) else C);

   function Lower_Map return Maps.Mapping
   is ([for C in Character => Lower (C)])
   with Post => (for all C in Character => Lower_Map'Result (C) = Lower (C));
   type Ordering is (Less, Same, Greater);

   function Matching_Prefix
     (Left, Right : String; Count : Natural) return Boolean
   is (for all K in 0 .. Count - 1 =>
         Lower (Left (Left'First + K)) = Lower (Right (Right'First + K)))
   with Pre => Count <= Left'Length and then Count <= Right'Length;

   function Equal (Left, Right : String) return Boolean
   is (Left'Length = Right'Length
       and then Matching_Prefix (Left, Right, Left'Length));

   function Compare (Left, Right : String) return Ordering
   with
     Post =>
       (Static =>
          (declare
             Common : constant Natural :=
               Natural'Min (Left'Length, Right'Length);
           begin
             (Compare'Result = Same) = Equal (Left, Right)
             and then (if Matching_Prefix (Left, Right, Common)
                       then
                         Compare'Result
                         = (if Left'Length < Right'Length
                            then Less
                            elsif Left'Length > Right'Length
                            then Greater
                            else Same)
                       else
                         (for some K in 0 .. Common - 1 =>
                            Matching_Prefix (Left, Right, K)
                            and then (declare
                                        A : constant Character :=
                                          Lower (Left (Left'First + K));
                                        B : constant Character :=
                                          Lower (Right (Right'First + K));
                                      begin
                                        A /= B
                                        and then Compare'Result
                                                 = (if A < B
                                                    then Less
                                                    else Greater))))));

   --  FNV-1a on the folded bytes, for hash-table keys.
   type Hash_Code is mod 2**32;
   function Prefix_Hash (S : String; Count : Natural) return Hash_Code
   is (if Count = 0
       then 16#811C9DC5#
       else
         (Prefix_Hash (S, Count - 1)
          xor Character'Pos (Lower (S (S'First + (Count - 1)))))
         * 16#01000193#)
   with
     Ghost,
     Pre                => Count <= S'Length,
     Subprogram_Variant => (Decreases => Count);

   function Hash (S : String) return Hash_Code
   with Post => (Static => Hash'Result = Prefix_Hash (S, S'Length));

   procedure Equal_Hashes (Left, Right : String)
   with
     Ghost => Static,
     Pre   => Equal (Left, Right),
     Post  => Hash (Left) = Hash (Right);
end Fast_Strings.Caseless;
