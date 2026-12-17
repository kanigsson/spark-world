with Update_Clients; use Update_Clients;

package body Reversals
  with SPARK_Mode
is
   procedure In_Place (V : in out Vector) is
      N : constant Natural := Length (V);
   begin
      for I in 1 .. N / 2 loop
         Swap (V, I, N + 1 - I);
         pragma Loop_Invariant (Length (V) = N);
         pragma
           Loop_Invariant
             (for all K in 1 .. N =>
                Element (V, K)
                = (if K in I + 1 .. N - I
                   then Element (V'Loop_Entry, K)
                   else Element (V'Loop_Entry, N + 1 - K)));
      end loop;
   end In_Place;

   function Rebuilt (V : Vector) return Vector is
      N      : constant Natural := Length (V);
      Result : Vector := Empty;
   begin
      for I in 1 .. N loop
         Push (Result, Element (V, N + 1 - I));
         pragma Loop_Invariant (Length (Result) = I);
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                Model (Result) (K) = Model (V) (N + 1 - K));
      end loop;
      return Result;
   end Rebuilt;
end Reversals;
