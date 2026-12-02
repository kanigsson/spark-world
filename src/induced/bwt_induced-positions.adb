with BWT.Counting;
with BWT.Ranks;
with BWT.Permutations;

package body BWT_Induced.Positions
  with SPARK_Mode
is
   function Mapping_Of (SA : Numbers) return BWT.Ranks.Mapping is
      Map : BWT.Ranks.Mapping (1 .. SA'Length)
      with Relaxed_Initialization;
   begin
      for I in Map'Range loop
         Map (I) := SA (I);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Map (J)'Initialized and then Map (J) = SA (J));
      end loop;
      pragma Assert (Map'Initialized);
      return Map;
   end Mapping_Of;

   function Inverse (SA : Numbers) return Numbers is
      Map    : constant BWT.Ranks.Mapping := Mapping_Of (SA);
      Inv    : constant BWT.Ranks.Mapping := BWT.Permutations.Inverse (Map);
      Result : Numbers (1 .. SA'Length)
      with Relaxed_Initialization;
   begin
      for I in Result'Range loop
         Result (I) := Inv (I);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Result (J)'Initialized and then Result (J) = Inv (J));
      end loop;
      pragma Assert (Result'Initialized);
      return Result;
   end Inverse;

   function Locations (SA : Numbers) return Numbers is
      Result : Numbers (1 .. SA'Length) := (others => 0);
   begin
      for I in SA'Range loop
         if SA (I) > 0 then
            Result (SA (I)) := I;
         end if;
         pragma
           Loop_Invariant
             (for all P in SA'Range =>
                Result (P) in 0 .. SA'Length
                and then (if Result (P) > 0 then SA (Result (P)) = P));
         pragma
           Loop_Invariant
             (for all J in 1 .. I => (if SA (J) > 0 then Result (SA (J)) = J));
      end loop;
      return Result;
   end Locations;

   procedure Total_Coverage (SA, Loc : Numbers) is
   begin
      pragma Assert (Permutation (Loc));
      declare
         Inv : constant Numbers := Inverse (Loc);
      begin
         for I in SA'Range loop
            pragma Assert (Loc (Inv (I)) = I);
            pragma Assert (SA (I) = Inv (I));
            pragma Loop_Invariant (for all J in 1 .. I => SA (J) = Inv (J));
         end loop;
      end;
   end Total_Coverage;

   procedure Half_Bound (SA, Marks : Numbers; M : Natural) is
      Seen : BWT.Counting.Flags (1 .. SA'Length) := (others => False);
   begin
      BWT.Counting.All_Clear (Seen);
      for I in 1 .. M loop
         pragma
           Loop_Invariant
             (BWT.Counting.Unseen (Seen, Seen'Length) + 2 * (I - 1)
                = SA'Length);
         pragma
           Loop_Invariant
             (for all P in Seen'Range =>
                Seen (P)
                = (for some J in 1 .. I - 1 =>
                     SA (J) = P or else SA (J) + 1 = P));
         declare
            P      : constant Positive := SA (I);
            Before : constant BWT.Counting.Flags := Seen;
         begin
            pragma Assert (not Seen (P));
            Seen (P) := True;
            BWT.Counting.Marked (Before, Seen, P);
            declare
               After_First : constant BWT.Counting.Flags := Seen;
            begin
               pragma Assert (not Seen (P + 1));
               Seen (P + 1) := True;
               BWT.Counting.Marked (After_First, Seen, P + 1);
            end;
         end;
      end loop;
   end Half_Bound;
end BWT_Induced.Positions;
