with BWT.Permutations;
with BWT_Induced.Suffixes.Kasai;

package body BWT_Induced.Suffixes
  with SPARK_Mode
is
   --  Number document ends in text order so the sorter needs one bucket
   --  per document end, even when the documents themselves are long.
   function Ordered_Ends
     (Stops : Boundaries; Text : Numbers; Last, Count : Natural) return Boolean
   is (for all I in 1 .. Last =>
         (if Stops (I)
          then
            Text (I + 1) in 1 .. Count
            and then (for all J in I + 1 .. Last =>
                        (if Stops (J) then Text (I + 1) < Text (J + 1)))))
   with
     Ghost,
     Pre =>
       Stops'First = 1
       and then Last <= Stops'Length
       and then Text'First = 1
       and then Last < Text'Last;

   function Encoded
     (S : String; Stops : Boundaries; Text : Numbers; Count : Natural)
      return Boolean
   is (Count <= Stops'Length
       and then Ordered_Ends (Stops, Text, Stops'Length, Count)
       and then (for all I in S'Range =>
                   (if not Is_Stop (Stops, I)
                    then Text (I + 1) = Count + 1 + Character'Pos (S (I)))))
   with
     Ghost,
     Pre =>
       Supported (S, Stops)
       and then Text'First = 1
       and then Text'Length = S'Length + 1;

   procedure Decode_Order
     (S        : String;
      Stops    : Boundaries;
      Text, SA : Numbers;
      Result   : Positions;
      Count    : Natural)
   with
     Ghost,
     Pre  =>
       Supported (S, Stops)
       and then Text'First = 1
       and then Text'Length = S'Length + 1
       and then SA'Length = Text'Length
       and then Permutation (SA)
       and then SA (1) = 1
       and then Result'First = 1
       and then Result'Length = S'Length
       and then Encoded (S, Stops, Text, Count)
       and then (for all R in Result'Range => Result (R) = SA (R + 1) - 1)
       and then (for all I in 2 .. SA'Last =>
                   (for all J in I + 1 .. SA'Last =>
                      Finite_LE (Text, SA (I), SA (J)))),
     Post => Is_Suffix_Array (S, Stops, Result)
   is
      procedure Decode_Pair (A, B : Positive)
      with
        Pre  =>
          Supported (S, Stops)
          and then Text'First = 1
          and then Text'Length = S'Length + 1
          and then Encoded (S, Stops, Text, Count)
          and then A in S'Range
          and then B in S'Range
          and then Finite_LE (Text, A + 1, B + 1),
        Post => Before (S, Stops, A, B)
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Finite_LE);
         procedure Convert_Prefix (K : Natural)
         with
           Pre                =>
             Supported (S, Stops)
             and then Text'First = 1
             and then Text'Length = S'Length + 1
             and then Encoded (S, Stops, Text, Count)
             and then A in S'Range
             and then B in S'Range
             and then Common (S, Stops, A, B, K),
           Post               => Finite_Common (Text, A + 1, B + 1, K),
           Subprogram_Variant => (Decreases => K)
         is
         begin
            if K > 0 then
               Convert_Prefix (K - 1);
               pragma Assert (Text (A + K) = Text (B + K));
            end if;
         end Convert_Prefix;
      begin
         for H in 0 .. S'Last - Positive'Max (A, B) + 1 loop
            if Common (S, Stops, A, B, H) then
               Convert_Prefix (H);
               pragma
                 Assert
                   (End_Key (Text, A + H + 1) <= End_Key (Text, B + H + 1));
            end if;
            pragma
              Loop_Invariant
                (for all K in 0 .. H =>
                   (if Common (S, Stops, A, B, K)
                    then Key (S, Stops, A + K) <= Key (S, Stops, B + K)));
         end loop;
      end Decode_Pair;
   begin
      pragma Assert (BWT.Ranks.Permutation (Result));
      for I in Result'Range loop
         for J in I + 1 .. Result'Last loop
            Decode_Pair (Result (I), Result (J));
            pragma
              Loop_Invariant
                (for all K in I + 1 .. J =>
                   Before (S, Stops, Result (I), Result (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all R in 1 .. I =>
                (for all J in R + 1 .. Result'Last =>
                   Before (S, Stops, Result (R), Result (J))));
      end loop;
   end Decode_Order;

   function Generalized_Suffix_Array
     (S : String; Stops : Boundaries) return Positions
   is
      Text   : Numbers (1 .. S'Length + 1) := [others => 0];
      SA     : Numbers (Text'Range);
      Result : Positions (S'Range) := [others => 1];
      Count  : Natural := 0;
   begin
      for P in Stops'Range loop
         if Stops (P) then
            Count := Count + 1;
            Text (P + 1) := Count;
         end if;
         pragma Loop_Invariant (Count <= P);
         pragma Loop_Invariant (Ordered_Ends (Stops, Text, P, Count));
         pragma Loop_Invariant (Text (1) = 0);
      end loop;
      for P in S'Range loop
         if not Is_Stop (Stops, P) then
            Text (P + 1) := Count + 1 + Character'Pos (S (P));
         end if;
         pragma
           Loop_Invariant (Ordered_Ends (Stops, Text, Stops'Length, Count));
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                (if not Is_Stop (Stops, I)
                 then Text (I + 1) = Count + 1 + Character'Pos (S (I))));
         pragma Loop_Invariant (Text (1) = 0);
         pragma
           Loop_Invariant
             (for all I in 2 .. P + 1 => Text (I) in 1 .. Count + 256);
      end loop;
      Sort_Marked (Text, Count + 257, SA);
      for R in Result'Range loop
         Result (R) := SA (R + 1) - 1;
         pragma
           Loop_Invariant (for all I in 1 .. R => Result (I) = SA (I + 1) - 1);
      end loop;
      Decode_Order (S, Stops, Text, SA, Result, Count);
      return Result;
   end Generalized_Suffix_Array;

   function Suffix_Array (S : String) return Positions
   is (Generalized_Suffix_Array (S, No_Boundaries));

   function Permuted_LCP
     (S : String; SA : Positions; Stops : Boundaries := No_Boundaries)
      return Lengths
   is
      Rank   : constant Positions := BWT.Permutations.Inverse (SA)
      with Ghost;
      Result : Lengths (S'Range) := [others => 0];
      H      : Natural := 0;

      function Predecessor (P : Positive) return Natural
      is (if Rank (P) = 1 then 0 else SA (Rank (P) - 1))
      with
        Ghost,
        Pre =>
          P in Rank'Range and then SA'First = 1 and then Rank (P) in SA'Range;
   begin
      --  Store each suffix's lexicographic predecessor (Phi) in the output.
      --  The text-order scan consumes each link before replacing it.
      for R in SA'Range loop
         Result (SA (R)) := (if R = 1 then 0 else SA (R - 1));
         pragma
           Loop_Invariant
             (for all I in 1 .. R => Result (SA (I)) = Predecessor (SA (I)));
      end loop;
      pragma Assert (for all P in S'Range => Result (P) = Predecessor (P));
      for P in S'Range loop
         pragma
           Assert
             (if H > 0
                then
                  Rank (P) > 1
                  and then Common (S, Stops, P, SA (Rank (P) - 1), H));
         if Result (P) = 0 then
            H := 0;
         else
            declare
               Q     : constant Positive := Result (P);
               Limit : constant Natural := S'Last - Positive'Max (P, Q) + 1;
            begin
               while H < Limit
                 and then S (P + H) = S (Q + H)
                 and then (Stops'Length = 0
                           or else (not Stops (P + H)
                                    and then not Stops (Q + H)))
               loop
                  pragma Loop_Invariant (Common (S, Stops, P, Q, H));
                  pragma Loop_Variant (Increases => H);
                  H := H + 1;
               end loop;
               pragma Assert (Common (S, Stops, P, Q, H));
               pragma Assert (not Common (S, Stops, P, Q, H + 1));
               if H > 1 then
                  Kasai.Symmetric (S, Stops, P, Q, H);
                  Kasai.Carry (S, Stops, SA, Rank, Q, P, H - 1);
               end if;
            end;
         end if;
         Result (P) := H;
         pragma
           Loop_Invariant
             (for all I in P + 1 .. S'Last => Result (I) = Predecessor (I));
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                (if Rank (I) = 1
                 then Result (I) = 0
                 else
                   (Common (S, Stops, I, SA (Rank (I) - 1), Result (I))
                    and then not Common
                                   (S,
                                    Stops,
                                    I,
                                    SA (Rank (I) - 1),
                                    Result (I) + 1))));
         pragma
           Loop_Invariant
             (if H > 1
                then
                  P < S'Last
                  and then Rank (P + 1) > 1
                  and then Common
                             (S, Stops, P + 1, SA (Rank (P + 1) - 1), H - 1));
         if H > 0 then
            H := H - 1;
         end if;
      end loop;
      return Result;
   end Permuted_LCP;

   function LCP (PLCP : Lengths; SA : Positions) return Lengths
   is ([for R in SA'Range => PLCP (SA (R))]);
end BWT_Induced.Suffixes;
