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
