with Text_Lines;
with Spark_Diffs;

package Line_Alignments
  with SPARK_Mode, Always_Terminates
is
   use Text_Lines;
   use Spark_Diffs;
   --  Leave room for three input slices and conflict markers in a region.
   Max_Bytes : constant := Integer'Last / 256;
   function Indexed (Text : String; Ends : Boundaries) return Boolean
   is (Text'First = 1
       and then Text'Length <= Max_Bytes
       and then Ends'First = 0
       and then Ends'Last in 0 .. Text'Length
       and then Ends (0) = 0
       and then Ends (Ends'Last) = Text'Length
       and then (for all I in 1 .. Ends'Last =>
                   Ends (I - 1) < Ends (I) and then Ends (I) <= Text'Length));

   function Line (Text : String; Ends : Boundaries; I : Positive) return String
   is (Text (Ends (I - 1) + 1 .. Ends (I)))
   with Pre => Indexed (Text, Ends) and then I <= Ends'Last;

   function Same_Line
     (A  : String;
      EA : Boundaries;
      I  : Positive;
      B  : String;
      EB : Boundaries;
      J  : Positive) return Boolean
   is (Line (A, EA, I) = Line (B, EB, J))
   with
     Pre      =>
       Indexed (A, EA)
       and then Indexed (B, EB)
       and then I <= EA'Last
       and then J <= EB'Last,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Ordered (Pairs : Matches; N, M : Natural) return Boolean
   is (Pairs'First = 1
       and then Pairs'Length <= Natural'Min (N, M)
       and then (for all I in Pairs'Range =>
                   Pairs (I).X <= N
                   and then Pairs (I).Y <= M
                   and then (if I > 1
                             then
                               Pairs (I - 1).X < Pairs (I).X
                               and then Pairs (I - 1).Y < Pairs (I).Y)));

   procedure Match_Lines
     (Base, Side : String;
      B, S       : Boundaries;
      Pairs      : out Matches;
      Last       : out Natural)
   with
     Pre  =>
       Indexed (Base, B)
       and then Indexed (Side, S)
       and then Pairs'First = 1
       and then Pairs'Last = Natural'Min (B'Last, S'Last),
     Post =>
       Last <= Pairs'Length
       and then Ordered (Pairs (1 .. Last), B'Last, S'Last)
       and then (for all I in 1 .. Last =>
                   Same_Line (Base, B, Pairs (I).X, Side, S, Pairs (I).Y));
end Line_Alignments;
