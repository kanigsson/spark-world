package Subtotals
  with SPARK_Mode, Pure, Always_Terminates
is
   -- Count the hits in a window of up to 255 bytes.
   function Hits (S : String; C : Character; N : Natural) return Natural
   is (if N = 0 then 0 else Hits (S, C, N - 1) + Boolean'Pos (S (N) = C))
   with
     Ghost,
     Pre                => S'First = 1 and N <= S'Length,
     Post               => Hits'Result <= N,
     Subprogram_Variant => (Decreases => N);

   function Window
     (S : String; C : Character; Skip, Size : Natural) return Natural
   with
     Pre  => S'First = 1 and Size <= 255 and Skip <= S'Length - Size,
     Post => Window'Result + Hits (S, C, Skip) = Hits (S, C, Skip + Size);

   -- How many bytes will a batch of variable-length records occupy?
   type Lengths is array (Positive range <>) of Natural range 0 .. 3;
   function Bytes (L : Lengths; N : Natural) return Natural
   is (if N = 0 then 0 else Bytes (L, N - 1) + L (N))
   with
     Ghost,
     Pre                =>
       L'First = 1 and N <= L'Length and N <= Natural'Last / 3,
     Post               => Bytes'Result <= 3 * N,
     Subprogram_Variant => (Decreases => N);

   function Batch (L : Lengths; Skip, Size : Natural) return Natural
   with
     Pre  =>
       L'First = 1
       and L'Length <= Natural'Last / 3
       and Size <= 85
       and Skip <= L'Length - Size,
     Post => Batch'Result + Bytes (L, Skip) = Bytes (L, Skip + Size);
end Subtotals;
