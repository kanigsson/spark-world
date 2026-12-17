package body Vectors.Updates
  with SPARK_Mode
is
   procedure Replace (V : in out Vector; I : Positive; X : Character) is
   begin
      V.Data (I) := X;
   end Replace;
end Vectors.Updates;
