package Gates
  with SPARK_Mode
is
   function Choose (Enable, Input, Fallback : Boolean) return Boolean
   is (if Enable then Input else Fallback);

   function Unrelated return Integer
   is (42);
end Gates;
