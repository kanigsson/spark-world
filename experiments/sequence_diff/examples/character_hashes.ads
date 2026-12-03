package Character_Hashes
  with SPARK_Mode, Pure
is
   function Hash (Value : Character) return Natural
   is (Character'Pos (Value));
end Character_Hashes;
