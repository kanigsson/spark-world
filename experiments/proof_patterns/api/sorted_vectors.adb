package body Sorted_Vectors
  with SPARK_Mode
is
   procedure Insert (V : in out Vector; I : Positive; X : Character) is
   begin
      V.Data (I + 1 .. V.N + 1) := V.Data (I .. V.N);
      V.Data (I) := X;
      V.N := V.N + 1;
   end Insert;

   procedure Delete (V : in out Vector; I : Positive) is
   begin
      V.Data (I .. V.N - 1) := V.Data (I + 1 .. V.N);
      V.N := V.N - 1;
   end Delete;
end Sorted_Vectors;
