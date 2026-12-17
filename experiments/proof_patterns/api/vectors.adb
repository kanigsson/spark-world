package body Vectors
  with SPARK_Mode
is
   function Empty return Vector
   is ((others => <>));

   function Length (V : Vector) return Natural
   is (V.N);

   function Element (V : Vector; I : Positive) return Character
   is (V.Data (I));

   procedure Push (V : in out Vector; X : Character) is
   begin
      V.N := V.N + 1;
      V.Data (V.N) := X;
   end Push;

   procedure Pop (V : in out Vector) is
   begin
      V.N := V.N - 1;
   end Pop;
end Vectors;
