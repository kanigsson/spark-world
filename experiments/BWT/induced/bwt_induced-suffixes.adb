package body BWT_Induced.Suffixes
  with SPARK_Mode
is
   function Is_Stop (Stops : Boundaries; P : Positive) return Boolean
   is (P in Stops'Range and then Stops (P));

   function Generalized_Suffix_Array
     (S : String; Stops : Boundaries) return Positions
   is
      Text   : Numbers (1 .. S'Length + 1) := [others => 0];
      SA     : Numbers (Text'Range);
      Result : Positions (S'Range);
   begin
      for P in S'Range loop
         Text (P + 1) :=
           (if Is_Stop (Stops, P)
            then P
            else Stops'Length + 1 + Character'Pos (S (P)));
         pragma Loop_Invariant (Text (1) = 0);
         pragma
           Loop_Invariant
             (for all I in 2 .. P + 1 => Text (I) in 1 .. Stops'Length + 256);
      end loop;
      Sort_Marked (Text, Stops'Length + 257, SA);
      for R in Result'Range loop
         Result (R) := SA (R + 1) - 1;
      end loop;
      return Result;
   end Generalized_Suffix_Array;

   function Suffix_Array (S : String) return Positions
   is (Generalized_Suffix_Array (S, No_Boundaries));

   function Permuted_LCP
     (S : String; SA : Positions; Stops : Boundaries := No_Boundaries)
      return Lengths
   is
      Rank   : Positions (S'Range) := [others => 1];
      Result : Lengths (S'Range);
      H      : Natural := 0;
   begin
      for R in SA'Range loop
         Rank (SA (R)) := R;
         pragma Loop_Invariant (for all V of Rank => V in SA'Range);
      end loop;
      for P in S'Range loop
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
                  pragma Loop_Variant (Increases => H);
                  H := H + 1;
               end loop;
            end;
         end if;
         Result (P) := H;
         if H > 0 then
            H := H - 1;
         end if;
      end loop;
      return Result;
   end Permuted_LCP;

   function LCP (PLCP : Lengths; SA : Positions) return Lengths is
      Result : Lengths (SA'Range);
   begin
      for R in SA'Range loop
         Result (R) := PLCP (SA (R));
      end loop;
      return Result;
   end LCP;
end BWT_Induced.Suffixes;
