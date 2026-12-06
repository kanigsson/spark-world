with BWT_Induced.Suffixes.Fast;
with BWT.Permutations;
with System;
with BWT_Induced.Suffixes.Kasai;

package body BWT_Induced.Suffixes
  with SPARK_Mode
is
   function Workspace_Bytes (Length : Workspace_Length) return Natural is
      subtype Empty is Workspace (0, 0, 0);
      Header     : constant Natural := Empty'Object_Size / System.Storage_Unit;
      Slot_Bytes : constant Natural :=
        Integer_Slots'Component_Size / System.Storage_Unit;
      Run_Bytes  : constant Natural :=
        Run_List'Component_Size / System.Storage_Unit;
   begin
      return
        Header
        + Slot_Bytes * (Length + 5 * (Length / 2))
        + Run_Bytes * (2 * (Length / 4));
   end Workspace_Bytes;

   procedure Suffix_Array
     (S : String; Work : in out Workspace; Result : out Positions) is
   begin
      Fast.Construct_Into (S, Work, Result);
   end Suffix_Array;

   function Generalized_Suffix_Array
     (S : String; Stops : Boundaries) return Positions
   is (Fast.Construct (S, Stops));

   function Suffix_Array (S : String) return Positions
   is (Generalized_Suffix_Array (S, No_Boundaries));

   function Permuted_LCP
     (S : String; SA : Positions; Stops : Boundaries := No_Boundaries)
      return Lengths
   is
      Rank             : constant Positions := BWT.Permutations.Inverse (SA)
      with Ghost;
      Result           : Lengths (S'Range) := [others => 0];
      H                : Natural := 0;
      Next_Predecessor : Natural := 0;
      Zero_Ends        : constant Boolean :=
        Stops'Length > 0
        and then (for all I in S'Range =>
                    Stops (I) = (S (I) = Character'Val (0)));

      function Predecessor (P : Positive) return Natural
      is (if Rank (P) = 1 then 0 else SA (Rank (P) - 1))
      with
        Ghost,
        Pre =>
          P in Rank'Range and then SA'First = 1 and then Rank (P) in SA'Range;
      procedure Extend (P, Q : Positive; H : in out Natural)
      with
        Inline,
        Pre  =>
          Supported (S, Stops)
          and then P in S'Range
          and then Q in S'Range
          and then (if Zero_Ends
                    then
                      Stops'Length = S'Length
                      and then (for all I in S'Range =>
                                  Stops (I) = (S (I) = Character'Val (0))))
          and then Common (S, Stops, P, Q, H),
        Post =>
          Common (S, Stops, P, Q, H)
          and then H <= S'Last - Positive'Max (P, Q) + 1
          and then not Common (S, Stops, P, Q, H + 1)
      is
         Limit : constant Natural := S'Last - Positive'Max (P, Q) + 1;
      begin
         if Stops'Length = 0 then
            while H < Limit and then S (P + H) = S (Q + H) loop
               pragma Loop_Invariant (Common (S, Stops, P, Q, H));
               pragma Loop_Variant (Increases => H);
               H := H + 1;
            end loop;
            pragma Assert (not Common (S, Stops, P, Q, H + 1));
         elsif Zero_Ends then
            --  Equal bytes reach a zero separator together.
            while H < Limit
              and then S (P + H) /= Character'Val (0)
              and then S (P + H) = S (Q + H)
            loop
               pragma Loop_Invariant (Common (S, Stops, P, Q, H));
               pragma Loop_Variant (Increases => H);
               H := H + 1;
            end loop;
            pragma
              Assert
                (if H < Limit and then S (P + H) = Character'Val (0)
                   then Is_Stop (Stops, P + H));
            pragma Assert (not Common (S, Stops, P, Q, H + 1));
         else
            while H < Limit
              and then S (P + H) = S (Q + H)
              and then not Stops (P + H)
              and then not Stops (Q + H)
            loop
               pragma Loop_Invariant (Common (S, Stops, P, Q, H));
               pragma Loop_Variant (Increases => H);
               H := H + 1;
            end loop;
            pragma Assert (not Common (S, Stops, P, Q, H + 1));
         end if;
         pragma Assert (Common (S, Stops, P, Q, H));
         pragma Assert (not Common (S, Stops, P, Q, H + 1));
      end Extend;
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
            Next_Predecessor := 0;
         else
            declare
               Q : constant Positive := Result (P);
            begin
               --  Consecutive predecessor positions inherit the exact LCP
               --  from the previous pair after dropping its first byte.
               if Q /= Next_Predecessor then
                  Extend (P, Q, H);
               end if;
               if H > 0 then
                  Next_Predecessor := Q + 1;
                  if Q < S'Last and then P < S'Last then
                     Kasai.Next_Exact (S, Stops, P, Q, H);
                  end if;
               else
                  Next_Predecessor := 0;
               end if;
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
         pragma
           Loop_Invariant
             (if Next_Predecessor in S'Range and then P < S'Last
                then
                  H > 0
                  and then Common (S, Stops, P + 1, Next_Predecessor, H - 1)
                  and then not Common (S, Stops, P + 1, Next_Predecessor, H));
         if H > 0 then
            H := H - 1;
         end if;
      end loop;
      return Result;
   end Permuted_LCP;

   function LCP (PLCP : Lengths; SA : Positions) return Lengths is
      Result : Lengths (SA'Range)
      with Relaxed_Initialization;
      R      : Positive := 1;
   begin
      while R + 7 <= SA'Length loop
         pragma Loop_Invariant (R in 1 .. SA'Length + 1);
         pragma
           Loop_Invariant
             (for all J in 1 .. R - 1 =>
                Result (J)'Initialized and then Result (J) = PLCP (SA (J)));
         pragma Loop_Variant (Increases => R);
         Result (R .. R + 7) :=
           [PLCP (SA (R)),
            PLCP (SA (R + 1)),
            PLCP (SA (R + 2)),
            PLCP (SA (R + 3)),
            PLCP (SA (R + 4)),
            PLCP (SA (R + 5)),
            PLCP (SA (R + 6)),
            PLCP (SA (R + 7))];
         R := R + 8;
      end loop;
      for J in R .. SA'Last loop
         Result (J) := PLCP (SA (J));
         pragma
           Loop_Invariant
             (for all I in 1 .. J =>
                Result (I)'Initialized and then Result (I) = PLCP (SA (I)));
      end loop;
      return Result;
   end LCP;
end BWT_Induced.Suffixes;
