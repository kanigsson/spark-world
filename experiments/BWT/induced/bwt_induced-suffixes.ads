with BWT.Ranks;

package BWT_Induced.Suffixes
  with SPARK_Mode
is
   subtype Positions is BWT.Ranks.Mapping;
   type Lengths is array (Positive range <>) of Natural;
   type Boundaries is array (Positive range <>) of Boolean with Pack;
   No_Boundaries : constant Boundaries (1 .. 0) := [];

   --  A marked position terminates a document. Its byte is ignored and its
   --  empty suffix is included. Equal suffixes sort in document order.
   --  An empty mask denotes an ordinary byte string with an implicit end.
   function Supported (S : String; Stops : Boundaries) return Boolean
   is (BWT.Supported (S)
       and then S'Length < BWT.Max_Length
       and then Stops'First = 1
       and then (Stops'Length = 0
                 or else (Stops'Length = S'Length
                          and then Stops (Stops'Last)
                          and then Stops'Length <= BWT.Max_Length - 257)));

   function Suffix_Array (S : String) return Positions
   with Pre => Supported (S, No_Boundaries);

   function Generalized_Suffix_Array
     (S : String; Stops : Boundaries) return Positions
   with Pre => Supported (S, Stops);

   --  SA must be the suffix array of S under the same document boundaries.
   function Permuted_LCP
     (S : String; SA : Positions; Stops : Boundaries := No_Boundaries)
      return Lengths
   with
     Pre =>
       Supported (S, Stops)
       and then SA'Length = S'Length
       and then BWT.Ranks.Permutation (SA);

   function LCP (PLCP : Lengths; SA : Positions) return Lengths
   with
     Pre =>
       PLCP'First = 1
       and then PLCP'Length = SA'Length
       and then BWT.Ranks.Permutation (SA);
end BWT_Induced.Suffixes;
