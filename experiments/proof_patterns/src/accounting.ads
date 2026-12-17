package Accounting
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Slot is Positive range 1 .. 100;
   type Bitmap is array (Slot) of Boolean;

   function Used (B : Bitmap; N : Natural) return Natural
   is (if N = 0 then 0 else Used (B, N - 1) + Boolean'Pos (B (N)))
   with
     Ghost,
     Pre                => N <= Slot'Last,
     Post               => Used'Result <= N,
     Subprogram_Variant => (Decreases => N);

   procedure Reserve (B : in out Bitmap; At_Slot : Slot)
   with
     Pre  => not B (At_Slot),
     Post =>
       B = (B'Old with delta At_Slot => True)
       and then Used (B, Slot'Last) = Used (B'Old, Slot'Last) + 1;

   procedure Move (B : in out Bitmap; Source, Target : Slot)
   with
     Pre  => B (Source) and not B (Target),
     Post =>
       (for all K in Slot =>
          B (K)
          = (if K = Source
             then False
             elsif K = Target
             then True
             else B'Old (K)))
       and then Used (B, Slot'Last) = Used (B'Old, Slot'Last);
end Accounting;
