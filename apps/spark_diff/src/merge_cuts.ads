with Spark_Diffs; use Spark_Diffs;
with Line_Alignments;

package Merge_Cuts
  with SPARK_Mode, Always_Terminates
is
   subtype Size is Natural range 0 .. Line_Alignments.Max_Bytes;
   type Cut is record
      Enabled  : Boolean;
      Position : Natural;
      Block    :
        Natural; -- number of preceding kept pairs, a witness for the gap
   end record;
   type Cut_Map is array (Natural range <>) of Cut;
   function Fits (Map : Cut_Map; N, M : Size) return Boolean
   is (Map'First = 0
       and then Map'Last = 2 * N + 1
       and then Map (0).Enabled
       and then Map (0).Position = 0
       and then Map (Map'Last).Enabled
       and then Map (Map'Last).Position = M
       and then (for all I in Map'Range =>
                   Map (I).Position <= M
                   and then (if I > 0
                             then Map (I - 1).Position <= Map (I).Position)));

   --  Between consecutive kept lines (including start/end sentinels), only
   --  the two edges of the edit are legal cuts. If the edit consumes no
   --  base lines, its two cuts describe an insertion at one base gap.
   function In_Block (P : Matches; K, G : Natural) return Boolean
   is (K <= P'Length
       and then (K = 0 or else P (K).X <= G)
       and then (K = P'Length or else G < P (K + 1).X))
   with Pre => P'First = 1;

   function Gap_Value (K, G, X, Y, U, V : Natural; After : Boolean) return Cut
   is ((Enabled  => G = X or else G = U,
        Block    => K,
        Position => (if G = U and then (X < U or else After) then V else Y)));

   function At_Gap
     (P : Matches; K, G, N, M : Natural; After : Boolean) return Cut
   is (Gap_Value
         (K,
          G,
          (if K = 0 then 0 else P (K).X),
          (if K = 0 then 0 else P (K).Y),
          (if K = P'Length then N else P (K + 1).X - 1),
          (if K = P'Length then M else P (K + 1).Y - 1),
          After))
   with Pre => P'First = 1 and then K <= P'Length;
   function Model (Map : Cut_Map; P : Matches; N, M : Size) return Boolean
   is (for all I in Map'Range =>
         In_Block (P, Map (I).Block, I / 2)
         and then Map (I)
                  = At_Gap (P, Map (I).Block, I / 2, N, M, I mod 2 = 1))
   with
     Pre =>
       Line_Alignments.Ordered (P, N, M)
       and then Map'First = 0
       and then Map'Last = 2 * N + 1;

   procedure Build (P : Matches; N, M : Size; Map : out Cut_Map)
   with
     Pre  =>
       Line_Alignments.Ordered (P, N, M)
       and then Map'First = 0
       and then Map'Last = 2 * N + 1,
     Post => Fits (Map, N, M) and then Model (Map, P, N, M);
end Merge_Cuts;
