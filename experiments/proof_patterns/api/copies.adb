with Vectors.Updates;

package body Copies
  with SPARK_Mode
is
   function Create (S : String) return Buffer is
      B : Buffer := (V => Vectors.Empty);
   begin
      for K in S'Range loop
         Vectors.Push (B.V, S (K));
         pragma Loop_Invariant (Vectors.Model (B.V) = S (1 .. K));
      end loop;
      return B;
   end Create;

   procedure Copy (B : in out Buffer; First : Positive; S : String) is
   begin
      for I in First .. First - 1 + S'Length loop
         Vectors.Updates.Replace (B.V, I, S (S'First + (I - First)));
         pragma Loop_Invariant (Length (B) = Length (B'Loop_Entry));
         pragma
           Loop_Invariant
             (for all K in 1 .. Length (B'Loop_Entry) =>
                Vectors.Model (B.V) (K)
                = (if K in First .. I
                   then S (S'First + (K - First))
                   else Vectors.Model (B'Loop_Entry.V) (K)));
      end loop;
   end Copy;
end Copies;
