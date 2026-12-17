package Witnesses
  with SPARK_Mode, Pure, Always_Terminates
is
   type Samples is array (Positive range <>) of Integer;

   function Maximum (A : Samples) return Integer
   with
     Pre  => A'First = 1 and A'Length > 0,
     Post =>
       (for all I in A'Range => A (I) <= Maximum'Result)
       and then (for some I in A'Range => A (I) = Maximum'Result);

   function Has_Drop (A : Samples) return Boolean
   with
     Pre  => A'First = 1,
     Post =>
       Has_Drop'Result = (for some I in 2 .. A'Last => A (I) < A (I - 1));
end Witnesses;
