package body Sequence_Diffs.Distances.Shortest_Scripts
  with SPARK_Mode
is

   type Endpoint is record
      P, Q : Count;  -- deletion and insertion counts
   end record;

   function Closed_At (A, B : Sequence; P, Q, H : Count) return Boolean
   is (P + H >= A'Length
       or else Q + H >= B'Length
       or else A (A'First + (P + H)) /= B (B'First + (Q + H)));

   --  With H keeps the edit graph coordinates are (P + H, Q + H).
   --  Edits may cross an input boundary, keeps always stay inside both.
   function Snake (A, B : Sequence; P, Q, Start : Count) return Count
   with
     Pre  =>
       In_Range (A, B) and then Start <= Natural'Min (A'Length, B'Length),
     Post =>
       Snake'Result in Start .. Natural'Min (A'Length, B'Length)
       and then Closed_At (A, B, P, Q, Snake'Result)
       and then (for all H in Start + 1 .. Snake'Result =>
                   P + H <= A'Length
                   and then Q + H <= B'Length
                   and then A (A'First + (P + H - 1))
                            = B (B'First + (Q + H - 1)))
   is
      H : Count := Start;
   begin
      while not Closed_At (A, B, P, Q, H) loop
         pragma Loop_Variant (Decreases => A'Length - H);
         pragma
           Loop_Invariant (H in Start .. Natural'Min (A'Length, B'Length));
         pragma
           Loop_Invariant
             (for all K in Start + 1 .. H =>
                P + K <= A'Length
                and then Q + K <= B'Length
                and then A (A'First + (P + K - 1))
                         = B (B'First + (Q + K - 1)));
         H := H + 1;
      end loop;
      return H;
   end Snake;

   function Reach (A, B : Sequence; P, Q : Count) return Count
   is (Snake
         (A,
          B,
          P,
          Q,
          Count'Max
            ((if P = 0 then 0 else Reach (A, B, P - 1, Q)),
             (if Q = 0 then 0 else Reach (A, B, P, Q - 1)))))
   with
     Ghost,
     Pre                => In_Range (A, B),
     Post               =>
       Reach'Result <= Natural'Min (A'Length, B'Length)
       and then Closed_At (A, B, P, Q, Reach'Result),
     Subprogram_Variant => (Decreases => P + Q);

   function Advance
     (A, B : Sequence; P, Q, Deleted, Inserted : Count) return Count
   with
     Pre  =>
       In_Range (A, B)
       and then Deleted = (if P = 0 then 0 else Reach (A, B, P - 1, Q))
       and then Inserted = (if Q = 0 then 0 else Reach (A, B, P, Q - 1)),
     Post => Advance'Result = Reach (A, B, P, Q)
   is
   begin
      return Snake (A, B, P, Q, Count'Max (Deleted, Inserted));
   end Advance;

   procedure Monotone (A, B : Sequence; P, Q, U, V : Count)
   with
     Ghost,
     Pre  => In_Range (A, B) and then P <= U and then Q <= V,
     Post => Reach (A, B, P, Q) <= Reach (A, B, U, V)
   is
   begin
      for K in P + 1 .. U loop
         pragma Loop_Invariant (Reach (A, B, P, Q) <= Reach (A, B, K - 1, Q));
         pragma Assert (Reach (A, B, K - 1, Q) <= Reach (A, B, K, Q));
      end loop;
      for K in Q + 1 .. V loop
         pragma Loop_Invariant (Reach (A, B, P, Q) <= Reach (A, B, U, K - 1));
         pragma Assert (Reach (A, B, U, K - 1) <= Reach (A, B, U, K));
      end loop;
   end Monotone;

   --  Any common subsequence can follow its gaps and keeps behind the
   --  frontier. A longest one witnesses arrival by the optimum edit depth.
   procedure Witness (A, B : Sequence; E : out Endpoint)
   with
     Ghost,
     Pre  => In_Range (A, B),
     Post =>
       E.P <= A'Length
       and then E.Q <= B'Length
       and then E.P + E.Q = Optimum (A, B, A'Length, B'Length, Insert_Delete)
       and then E.P + Reach (A, B, E.P, E.Q) >= A'Length
       and then E.Q + Reach (A, B, E.P, E.Q) >= B'Length
   is
      Pairs : Matches (1 .. Natural'Min (A'Length, B'Length));
      H     : Natural;
      P, Q  : Count := 0;
   begin
      Witnesses.Hirschberg (A, B, Pairs, H);
      for K in 1 .. H loop
         pragma Loop_Invariant (Reach (A, B, P, Q) >= K - 1);
         pragma
           Loop_Invariant
             (if K = 1
                then P = 0 and then Q = 0
                else
                  P + (K - 1) = Pairs (K - 1).X
                  and then Q + (K - 1) = Pairs (K - 1).Y);
         Monotone (A, B, P, Q, Pairs (K).X - K, Pairs (K).Y - K);
         P := Pairs (K).X - K;
         Q := Pairs (K).Y - K;
         pragma Assert (A (A'First + (P + K - 1)) = B (B'First + (Q + K - 1)));
         pragma Assert (Reach (A, B, P, Q) >= K);
      end loop;
      E := (A'Length - H, B'Length - H);
      Monotone (A, B, P, Q, E.P, E.Q);
   end Witness;

   function Find_End (A, B : Sequence) return Endpoint
   with
     Pre  => In_Range (A, B),
     Post =>
       Find_End'Result.P <= A'Length
       and then Find_End'Result.Q <= B'Length
       and then Find_End'Result.P + Find_End'Result.Q
                <= Optimum (A, B, A'Length, B'Length, Insert_Delete)
       and then Find_End'Result.P
                + Reach (A, B, Find_End'Result.P, Find_End'Result.Q)
                >= A'Length
       and then Find_End'Result.Q
                + Reach (A, B, Find_End'Result.P, Find_End'Result.Q)
                >= B'Length
   is
      Row                            : array (0 .. A'Length) of Count :=
        [others => 0];
      D                              : Natural := 0;
      Target                         : Endpoint
      with Ghost;
      From_Delete, From_Insert, H, Q : Count;
      function Low (Depth : Natural) return Natural
      is (Integer'Max (0, Depth - B'Length));
      function High (Depth : Natural) return Natural
      is (Natural'Min (A'Length, Depth));
   begin
      Witness (A, B, Target);
      loop
         pragma Loop_Variant (Decreases => A'Length + B'Length - D);
         pragma Loop_Invariant (D <= Target.P + Target.Q);
         pragma
           Loop_Invariant
             (if D > 0
                then
                  (for all K in Low (D - 1) .. High (D - 1) =>
                     Row (K) = Reach (A, B, K, D - 1 - K)));
         for P in reverse Low (D) .. High (D) loop
            pragma
              Loop_Invariant
                (if D > 0
                   then
                     (for all K in
                        Low (D - 1) .. Natural'Min (High (D - 1), P) =>
                        Row (K) = Reach (A, B, K, D - 1 - K)));
            pragma
              Loop_Invariant (if D = Target.P + Target.Q then P >= Target.P);
            pragma
              Loop_Invariant
                (for all K in P + 1 .. High (D) =>
                   Row (K) = Reach (A, B, K, D - K));
            Q := D - P;
            From_Delete := (if P = 0 then 0 else Row (P - 1));
            From_Insert := (if Q = 0 then 0 else Row (P));
            H := Advance (A, B, P, Q, From_Delete, From_Insert);
            if P + H >= A'Length and then Q + H >= B'Length then
               return (P, Q);
            end if;
            Row (P) := H;
         end loop;
         pragma Assert (D < Target.P + Target.Q);
         D := D + 1;
      end loop;
   end Find_End;

   procedure Empty_Chain (A, B : Sequence; Pairs : Matches)
   with
     Ghost,
     Pre  => In_Range (A, B) and then Pairs'Length = 0,
     Post => Common (A, B, Pairs, 0, 0, A'Length, B'Length)
   is
   begin
      null;
   end Empty_Chain;

   procedure Prepend_Match
     (A, B    : Sequence;
      Pairs   : in out Matches;
      H, X, Y : Positive;
      Total   : Count)
   with
     Pre  =>
       In_Range (A, B)
       and then Pairs'First = 1
       and then H <= Total
       and then Total <= Pairs'Length
       and then X <= A'Length
       and then Y <= B'Length
       and then A (A'First + (X - 1)) = B (B'First + (Y - 1))
       and then (if H < Total
                 then Pairs (H + 1).X > X and then Pairs (H + 1).Y > Y)
       and then Common
                  (A, B, Pairs (H + 1 .. Total), 0, 0, A'Length, B'Length),
     Post =>
       Pairs (H) = (X, Y)
       and then Common (A, B, Pairs (H .. Total), 0, 0, A'Length, B'Length)
   is
   begin
      Pairs (H) := (X, Y);
   end Prepend_Match;

   procedure Take_Run
     (A, B                       : Sequence;
      P, Q, Start, Last_H, Total : Count;
      Pairs                      : in out Matches)
   with
     Pre  =>
       In_Range (A, B)
       and then Pairs'First = 1
       and then Total <= Pairs'Length
       and then Start <= Natural'Min (A'Length, B'Length)
       and then Last_H = Snake (A, B, P, Q, Start)
       and then Last_H <= Total
       and then Common
                  (A, B, Pairs (Last_H + 1 .. Total), 0, 0, A'Length, B'Length)
       and then (if Last_H < Total
                 then
                   Pairs (Last_H + 1).X > P + Last_H
                   and then Pairs (Last_H + 1).Y > Q + Last_H),
     Post =>
       Common (A, B, Pairs (Start + 1 .. Total), 0, 0, A'Length, B'Length)
       and then (if Start < Total
                 then
                   Pairs (Start + 1).X > P + Start
                   and then Pairs (Start + 1).Y > Q + Start)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Common);
   begin
      for H in reverse Start + 1 .. Last_H loop
         pragma
           Loop_Invariant
             (Common (A, B, Pairs (H + 1 .. Total), 0, 0, A'Length, B'Length));
         pragma
           Loop_Invariant
             (if H < Total
                then Pairs (H + 1).X > P + H and then Pairs (H + 1).Y > Q + H);
         Prepend_Match (A, B, Pairs, H, P + H, Q + H, Total);
      end loop;
   end Take_Run;

   procedure Myers (A, B : Sequence; S : out Script; Last : out Natural) is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Common);
      E                                  : constant Endpoint :=
        Find_End (A, B);
      Trace                              :
        array (0 .. E.P, 0 .. E.Q) of Count := [others => [others => 0]];
      P                                  : Count := E.P;
      Q                                  : Count := E.Q;
      Deleted, Inserted, Start, H, Total : Count;
      Pairs                              :
        Matches (1 .. Natural'Min (A'Length, B'Length)) := [others => (1, 1)];
   begin
      for U in 0 .. E.P loop
         pragma
           Loop_Invariant
             (for all I in 0 .. U - 1 =>
                (for all J in 0 .. E.Q => Trace (I, J) = Reach (A, B, I, J)));
         for V in 0 .. E.Q loop
            pragma
              Loop_Invariant
                (for all I in 0 .. U - 1 =>
                   (for all J in 0 .. E.Q =>
                      Trace (I, J) = Reach (A, B, I, J)));
            pragma
              Loop_Invariant
                (for all J in 0 .. V - 1 => Trace (U, J) = Reach (A, B, U, J));
            Deleted := (if U = 0 then 0 else Trace (U - 1, V));
            Inserted := (if V = 0 then 0 else Trace (U, V - 1));
            Trace (U, V) := Advance (A, B, U, V, Deleted, Inserted);
         end loop;
      end loop;
      Total := Trace (P, Q);
      Empty_Chain (A, B, Pairs (Total + 1 .. Total));
      H := Total;
      loop
         pragma Loop_Variant (Decreases => P + Q);
         pragma
           Loop_Invariant
             (P <= E.P
                and then Q <= E.Q
                and then H = Reach (A, B, P, Q)
                and then H <= Total);
         pragma
           Loop_Invariant
             (Common (A, B, Pairs (H + 1 .. Total), 0, 0, A'Length, B'Length));
         pragma
           Loop_Invariant
             (if H < Total
                then Pairs (H + 1).X > P + H and then Pairs (H + 1).Y > Q + H);
         Deleted := (if P = 0 then 0 else Trace (P - 1, Q));
         Inserted := (if Q = 0 then 0 else Trace (P, Q - 1));
         Start := Count'Max (Deleted, Inserted);
         pragma Assert (H = Snake (A, B, P, Q, Start));
         Take_Run (A, B, P, Q, Start, H, Total, Pairs);
         H := Start;
         exit when P = 0 and then Q = 0;
         if P > 0 and then (Q = 0 or else Deleted >= Inserted) then
            P := P - 1;
         else
            Q := Q - 1;
         end if;
      end loop;
      pragma Assert (H = 0);
      Witnesses.Lemma_Length_Bound
        (A, B, Pairs (1 .. Total), 0, 0, A'Length, B'Length);
      From_Matches (A, B, Pairs (1 .. Total), S, Last);
   end Myers;
end Sequence_Diffs.Distances.Shortest_Scripts;
