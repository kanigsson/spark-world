package body Sequence_Diffs.Distances
  with SPARK_Mode
is
   procedure Advance
     (A, B : Sequence; I : Positive; Metric : Edit_Metric; Row : in out Costs)
   is
      Diagonal, Above : Natural;
   begin
      Diagonal := Row (0);
      Row (0) := I;
      for J in 1 .. B'Length loop
         pragma
           Loop_Invariant (Diagonal = Optimum (A, B, I - 1, J - 1, Metric));
         pragma
           Loop_Invariant
             (for all K in 0 .. J - 1 =>
                Row (K) = Optimum (A, B, I, K, Metric));
         pragma
           Loop_Invariant
             (for all K in J .. B'Length =>
                Row (K) = Optimum (A, B, I - 1, K, Metric));
         pragma Loop_Invariant (Row (J - 1) <= Diagonal + 1);
         pragma
           Loop_Invariant
             (for all K in 1 .. J - 1 => abs (Row (K) - Row (K - 1)) <= 1);
         pragma Loop_Invariant (abs (Row (J) - Diagonal) <= 1);
         pragma
           Loop_Invariant
             (for all K in J + 1 .. B'Length =>
                abs (Row (K) - Row (K - 1)) <= 1);
         Above := Row (J);
         Row (J) :=
           Natural'Min
             (1 + Natural'Min (Above, Row (J - 1)),
              Diagonal
              + Diagonal_Cost
                  (A (A'First + (I - 1)), B (B'First + (J - 1)), Metric));
         Diagonal := Above;
      end loop;
   end Advance;

   procedure Prefix_Row
     (A, B : Sequence; N : Count; Metric : Edit_Metric; Row : out Costs) is
   begin
      Row := [others => 0];
      for J in Row'Range loop
         Row (J) := J;
         pragma
           Loop_Invariant
             (for all K in 0 .. J => Row (K) = Optimum (A, B, 0, K, Metric));
         pragma
           Loop_Invariant
             (for all K in 1 .. J => abs (Row (K) - Row (K - 1)) <= 1);
      end loop;
      for I in 1 .. N loop
         pragma
           Loop_Invariant
             (for all K in Row'Range =>
                Row (K) = Optimum (A, B, I - 1, K, Metric));
         pragma Loop_Invariant (Smooth (Row));
         Advance (A, B, I, Metric, Row);
      end loop;
   end Prefix_Row;

   function Reference (A, B : Sequence; Metric : Edit_Metric) return Natural is
      Row : Costs (0 .. B'Length);
   begin
      Prefix_Row (A, B, A'Length, Metric, Row);
      return Row (B'Length);
   end Reference;

   function Over_Limit (A, B : Sequence; I, J, Limit : Count) return Boolean
   is (Optimum (A, B, I, J, Levenshtein) > Limit)
   with
     Ghost,
     Pre => In_Range (A, B) and then I <= A'Length and then J <= B'Length;

   procedure Reject_Cell (A, B : Sequence; I, J, Limit : Count)
   with
     Ghost,
     Pre  =>
       In_Range (A, B)
       and then I in 1 .. A'Length
       and then J <= B'Length
       and then Over_Limit (A, B, I - 1, J, Limit)
       and then (if J > 0
                 then
                   Over_Limit (A, B, I - 1, J - 1, Limit)
                   and then Over_Limit (A, B, I, J - 1, Limit)),
     Post => Over_Limit (A, B, I, J, Limit)
   is
   begin
      null;
   end Reject_Cell;

   --  Every continuation crosses the exhausted row. Costs on every
   --  outgoing edge are nonnegative, including a zero-cost matching pair.
   procedure Reject_Remaining (A, B : Sequence; Row, Limit : Count)
   with
     Ghost,
     Pre  =>
       In_Range (A, B)
       and then Row <= A'Length
       and then (for all J in 0 .. B'Length =>
                   Over_Limit (A, B, Row, J, Limit)),
     Post => Over_Limit (A, B, A'Length, B'Length, Limit)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Over_Limit);
   begin
      for I in Row + 1 .. A'Length loop
         pragma
           Loop_Invariant
             (for all J in 0 .. B'Length =>
                Over_Limit (A, B, I - 1, J, Limit));
         for J in 0 .. B'Length loop
            Reject_Cell (A, B, I, J, Limit);
            pragma
              Loop_Invariant
                (for all K in 0 .. J => Over_Limit (A, B, I, K, Limit));
         end loop;
      end loop;
   end Reject_Remaining;

   function Ukkonen (A, B : Sequence; Limit : Count) return Natural is
      N   : constant Count := A'Length;
      M   : constant Count := B'Length;
      Cap : constant Natural := Limit + 1;
      function Low (I : Count) return Integer
      is (Integer'Max (-Limit, -I));
      function High (I : Count) return Integer
      is (Integer'Min (Limit, M - I));
      function Cell (I, J : Count) return Natural
      is (Natural'Min (Cap, Optimum (A, B, I, J, Levenshtein)))
      with Ghost, Pre => I <= N and then J <= M;
   begin
      if abs (N - M) > Limit then
         return Cap;
      end if;
      declare
         --  K = J - I. Scanning upward leaves both old-row inputs intact.
         Band        :
           array (-Integer'Min (N, Limit) .. Integer'Min (M, Limit))
           of Natural := [others => Cap];
         Left, Above : Natural;
         Viable      : Boolean;
         J           : Count;
      begin
         for K in 0 .. High (0) loop
            Band (K) := K;
            pragma
              Loop_Invariant (for all D in 0 .. K => Band (D) = Cell (0, D));
         end loop;
         for I in 1 .. N loop
            pragma
              Loop_Invariant
                (for all D in Low (I - 1) .. High (I - 1) =>
                   Band (D) = Cell (I - 1, I - 1 + D));
            Left := Cap;
            Viable := False;
            for K in Low (I) .. High (I) loop
               pragma
                 Loop_Invariant
                   (if not Viable
                      then (for all D in Low (I) .. K - 1 => Band (D) = Cap));
               pragma
                 Loop_Invariant
                   (for all D in Low (I) .. K - 1 =>
                      Band (D) = Cell (I, I + D));
               pragma
                 Loop_Invariant
                   (for all D in
                      Integer'Max (K, Low (I - 1)) .. High (I - 1) =>
                      Band (D) = Cell (I - 1, I - 1 + D));
               pragma
                 Loop_Invariant (if I + K > 0 then Left = Cell (I, I + K - 1));
               J := I + K;
               if J = 0 then
                  Left := I;
               else
                  Above :=
                    (if K + 1 <= High (I - 1) then Band (K + 1) else Cap);
                  pragma Assert (Above = Cell (I - 1, J));
                  pragma Assert (Band (K) = Cell (I - 1, J - 1));
                  Left :=
                    Natural'Min
                      (Cap,
                       Natural'Min
                         (1 + Natural'Min (Above, Left),
                          Band (K)
                          + Diagonal_Cost
                              (A (A'First + (I - 1)),
                               B (B'First + (J - 1)),
                               Levenshtein)));
               end if;
               Band (K) := Left;
               pragma Assert (Left = Cell (I, J));
               Viable := Viable or Left < Cap;
            end loop;
            if not Viable then
               for H in 0 .. M loop
                  if H - I in Low (I) .. High (I) then
                     pragma
                       Assert
                         (Band (H - I) = Cap
                            and then Band (H - I) = Cell (I, H));
                  else
                     pragma
                       Assert
                         (Optimum (A, B, I, H, Levenshtein) >= abs (I - H));
                  end if;
                  pragma Assert (Over_Limit (A, B, I, H, Limit));
                  pragma
                    Loop_Invariant
                      (for all K in 0 .. H => Over_Limit (A, B, I, K, Limit));
               end loop;
               Reject_Remaining (A, B, I, Limit);
               return Cap;
            end if;
         end loop;
         return Band (M - N);
      end;
   end Ukkonen;
end Sequence_Diffs.Distances;
