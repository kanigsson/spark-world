package body Array_Search.Sorting
  with SPARK_Mode
is
   function Exchanged (A, B : Vector; I, J : Positive) return Boolean
   is (A'First = B'First
       and then A'Last = B'Last
       and then I in A'Range
       and then J in I .. A'Last
       and then (for all K in A'Range =>
                   B (K)
                   = (if K = I then A (J) elsif K = J then A (I) else A (K))))
   with Ghost => Static;

   --  Only prefixes between the exchanged positions can differ in count.
   procedure Same_Count (A, B : Vector; I, J : Positive; X : Element)
   with
     Ghost => Static,
     Pre   => Exchanged (A, B, I, J),
     Post  => Occurrences (A, X) = Occurrences (B, X)
   is
   begin
      for K in A'Range loop
         pragma
           Loop_Invariant
             (Occurrences (A (A'First .. K), X)
                - Occurrences (B (B'First .. K), X)
                = (if K >= I and K < J
                   then Boolean'Pos (A (I) = X) - Boolean'Pos (A (J) = X)
                   else 0));
      end loop;
   end Same_Count;

   procedure Preserve (Original, A, B : Vector; I, J : Positive)
   with
     Ghost => Static,
     Pre   => Permutation (Original, A) and then Exchanged (A, B, I, J),
     Post  => Permutation (Original, B)
   is
   begin
      for K in Original'Range loop
         Same_Count (A, B, I, J, Original (K));
         pragma
           Loop_Invariant
             (for all P in Original'First .. K =>
                Occurrences (Original, Original (P))
                = Occurrences (B, Original (P)));
      end loop;
   end Preserve;

   function Minimum (Data : Vector) return Positive
   with
     Pre  => Data'Length > 0,
     Post =>
       (Static =>
          Minimum'Result in Data'Range
          and then (for all X of Data =>
                      Compare (Data (Minimum'Result), X) /= After))
   is
      Best : Positive := Data'First;
   begin
      for I in Data'Range loop
         if Compare (Data (I), Data (Best)) = Before then
            Best := I;
         end if;
         pragma Loop_Invariant (Best in Data'First .. I);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Data'First .. I =>
                   Compare (Data (Best), Data (J)) /= After));
      end loop;
      return Best;
   end Minimum;

   procedure Sort (Data : in out Vector) is
      Original : constant Vector := Data
      with Ghost => Static;
   begin
      for I in Data'Range loop
         pragma Loop_Invariant (Static => Permutation (Original, Data));
         pragma
           Loop_Invariant
             (Static =>
                (for all P in Data'First .. I - 1 =>
                   (for all Q in Data'Range =>
                      (if P < Q then Compare (Data (P), Data (Q)) /= After))));
         declare
            J     : constant Positive := Minimum (Data (I .. Data'Last));
            Saved : constant Vector := Data
            with Ghost => Static;
            Temp  : constant Element := Data (I);
         begin
            Data (I) := Data (J);
            Data (J) := Temp;
            Preserve (Original, Saved, Data, I, J);
         end;
      end loop;
   end Sort;
end Array_Search.Sorting;
