with BWT_Induced.Factors;

private package BWT_Induced.Spans
  with Ghost, SPARK_Mode
is

   function Exact (A : Numbers; P, Last : Positive) return Boolean
   is (A'First = 1
       and then Last <= A'Last
       and then P <= Last
       and then A (P) in 1 .. Last - P + 1
       and then (for all J in P + 1 .. P + A (P) - 1 => A (J) = 0)
       and then (if P + A (P) <= Last then A (P + A (P)) > 0))
   with Pre => A'First = 1 and then A'Length <= BWT.Max_Length;

   function Factor_Done (A : Numbers; Start, Last : Positive) return Boolean
   is (for all Q in Start .. Last => (if A (Q) > 0 then Exact (A, Q, Last)))
   with
     Pre      =>
       A'First = 1
       and then A'Length <= BWT.Max_Length
       and then Last <= A'Last
       and then Start <= Last + 1,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Empty_Factor (A : Numbers; Last : Positive)
   with
     Pre  =>
       A'First = 1 and then A'Length <= BWT.Max_Length and then Last <= A'Last,
     Post => Factor_Done (A, Last + 1, Last);

   function Prefix_Done
     (A, Ends : Numbers; Rows : BWT.Table; Cut : Positive) return Boolean
   is (for all Q in 1 .. Cut - 1 =>
         (if A (Q) > 0
          then
            Ends (Rows (Q).First) in Q .. Cut - 1
            and then Exact (A, Q, Ends (Rows (Q).First))))
   with
     Pre      =>
       A'First = 1
       and then Ends'First = 1
       and then Ends'Length = A'Length
       and then Factors.Layout (Rows, A'Length)
       and then Cut <= A'Length + 1,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Empty_Prefix (A, Ends : Numbers; Rows : BWT.Table)
   with
     Pre  =>
       A'First = 1
       and then Ends'First = 1
       and then Ends'Length = A'Length
       and then Factors.Layout (Rows, A'Length),
     Post => Prefix_Done (A, Ends, Rows, 1);

   procedure Finish_Prefix (A, Ends : Numbers; Rows : BWT.Table)
   with
     Pre  =>
       A'First = 1
       and then Ends'First = 1
       and then Ends'Length = A'Length
       and then Factors.Layout (Rows, A'Length)
       and then Prefix_Done (A, Ends, Rows, A'Length + 1),
     Post =>
       (for all Q in A'Range =>
          (if A (Q) > 0
           then
             Ends (Rows (Q).First) in Q .. A'Last
             and then Exact (A, Q, Ends (Rows (Q).First))));

   procedure Append_Factor
     (Old_A, A, Ends : Numbers; Rows : BWT.Table; F, Last : Positive)
   with
     Pre  =>
       Old_A'First = 1
       and then A'First = 1
       and then Old_A'Length = A'Length
       and then Ends'First = 1
       and then Ends'Length = A'Length
       and then Factors.Layout (Rows, A'Length)
       and then Last in F .. A'Last
       and then (for all J in 1 .. F - 1 => Old_A (J) = A (J))
       and then Prefix_Done (Old_A, Ends, Rows, F)
       and then (for all J in F .. Last => Ends (Rows (J).First) = Last)
       and then (Factor_Done (A, F, Last)
                 or else (F = Last and then A (F) = 0)),
     Post => Prefix_Done (A, Ends, Rows, Last + 1);

   procedure Preserve (Old_A, A : Numbers; P, Last : Positive)
   with
     Pre  =>
       Old_A'First = 1
       and then A'First = 1
       and then Old_A'Length = A'Length
       and then A'Length <= BWT.Max_Length
       and then Last in P .. A'Last
       and then Exact (Old_A, P, Last)
       and then (for all J in P .. Last => Old_A (J) = A (J)),
     Post => Exact (A, P, Last);

   procedure Extend (Old_A, A : Numbers; P, Next, Last : Positive)
   with
     Pre  =>
       Old_A'First = 1
       and then A'First = 1
       and then Old_A'Length = A'Length
       and then A'Length <= BWT.Max_Length
       and then Last in P .. A'Last
       and then Next in P + 1 .. Last + 1
       and then (for all J in P + 1 .. Last => A (J) = Old_A (J))
       and then (A (P) = 0 or else A (P) = Next - P)
       and then (for all J in P + 1 .. Next - 1 => Old_A (J) = 0)
       and then (if Next <= Last then Old_A (Next) > 0)
       and then Factor_Done (Old_A, P + 1, Last),
     Post => Factor_Done (A, P, Last);

   procedure Preserve_Prefix
     (Old_A, A, Ends : Numbers; Rows : BWT.Table; Cut : Positive)
   with
     Pre  =>
       Old_A'First = 1
       and then A'First = 1
       and then Old_A'Length = A'Length
       and then Ends'First = 1
       and then Ends'Length = A'Length
       and then Factors.Layout (Rows, A'Length)
       and then Cut <= A'Last + 1
       and then (for all J in 1 .. Cut - 1 => Old_A (J) = A (J))
       and then (for all Q in 1 .. Cut - 1 =>
                   (if Old_A (Q) > 0
                    then
                      Ends (Rows (Q).First) in Q .. Cut - 1
                      and then Exact (Old_A, Q, Ends (Rows (Q).First)))),
     Post =>
       (for all Q in 1 .. Cut - 1 =>
          (if A (Q) > 0
           then
             Ends (Rows (Q).First) in Q .. Cut - 1
             and then Exact (A, Q, Ends (Rows (Q).First))));
end BWT_Induced.Spans;
