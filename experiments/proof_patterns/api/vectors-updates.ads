package Vectors.Updates
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure Replace (V : in out Vector; I : Positive; X : Character)
   with
     Pre  => I <= Length (V),
     Post => Model (V) = (Model (V'Old) with delta I => X);
end Vectors.Updates;
