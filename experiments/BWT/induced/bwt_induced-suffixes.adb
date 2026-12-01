with BWT.Permutations;
with BWT_Induced.Suffixes.Kasai;

package body BWT_Induced.Suffixes
  with SPARK_Mode
is
   procedure Decode_Order
     (S : String; Stops : Boundaries; Text, SA : Numbers; Result : Positions)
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
       and then (for all I in S'Range => Text (I + 1) = Key (S, Stops, I))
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
          and then (for all I in S'Range => Text (I + 1) = Key (S, Stops, I))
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
             and then (for all I in S'Range =>
                         Text (I + 1) = Key (S, Stops, I))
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
   begin
      for P in S'Range loop
         Text (P + 1) := Key (S, Stops, P);
         pragma
           Loop_Invariant
             (for all I in 1 .. P => Text (I + 1) = Key (S, Stops, I));
         pragma Loop_Invariant (Text (1) = 0);
         pragma
           Loop_Invariant
             (for all I in 2 .. P + 1 => Text (I) in 1 .. Stops'Length + 256);
      end loop;
      Sort_Marked (Text, Stops'Length + 257, SA);
      for R in Result'Range loop
         Result (R) := SA (R + 1) - 1;
         pragma
           Loop_Invariant (for all I in 1 .. R => Result (I) = SA (I + 1) - 1);
      end loop;
      Decode_Order (S, Stops, Text, SA, Result);
      return Result;
   end Generalized_Suffix_Array;

   function Suffix_Array (S : String) return Positions
   is (Generalized_Suffix_Array (S, No_Boundaries));

   function Permuted_LCP
     (S : String; SA : Positions; Stops : Boundaries := No_Boundaries)
      return Lengths
   is
      Rank   : Positions (S'Range) := [others => 1];
      Result : Lengths (S'Range) := [others => 0];
      H      : Natural := 0;
   begin
      for R in SA'Range loop
         Rank (SA (R)) := R;
         pragma Loop_Invariant (for all I in 1 .. R => Rank (SA (I)) = I);
         pragma Loop_Invariant (for all V of Rank => V in SA'Range);
      end loop;
      declare
         Inv : constant Positions := BWT.Permutations.Inverse (SA)
         with Ghost;
      begin
         pragma Assert (for all P in S'Range => Rank (P) = Inv (P));
         pragma Assert (for all P in S'Range => SA (Rank (P)) = P);
      end;
      for P in S'Range loop
         pragma
           Assert
             (if H > 0
                then
                  Rank (P) > 1
                  and then Common (S, Stops, P, SA (Rank (P) - 1), H));
         if Rank (P) = 1 then
            H := 0;
         else
            declare
               Q : constant Positive := SA (Rank (P) - 1);
            begin
               while H <= S'Last - P
                 and then H <= S'Last - Q
                 and then not Is_Stop (Stops, P + H)
                 and then not Is_Stop (Stops, Q + H)
                 and then S (P + H) = S (Q + H)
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

   function LCP (PLCP : Lengths; SA : Positions) return Lengths is
      Result : Lengths (SA'Range) := [others => 0];
   begin
      for R in SA'Range loop
         Result (R) := PLCP (SA (R));
         pragma
           Loop_Invariant (for all I in 1 .. R => Result (I) = PLCP (SA (I)));
      end loop;
      return Result;
   end LCP;
end BWT_Induced.Suffixes;
