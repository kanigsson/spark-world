package body Geometry.Ordering
  with SPARK_Mode
is
   procedure Swap (Order, Rank : in out Indices; I, J : Positive)
   with
     Pre  =>
       I in Order'Range
       and then J in Order'Range
       and then Permutation (Order, Rank),
     Post =>
       Permutation (Order, Rank)
       and then Order
                = (Order'Old with delta I => Order'Old (J), J => Order'Old (I))
   is
      A : constant Positive := Order (I);
      B : constant Positive := Order (J);
   begin
      Order (I) := B;
      Order (J) := A;
      Rank (A) := J;
      Rank (B) := I;
   end Swap;

   procedure Sort (P : Keys; Order, Rank : out Indices) is
      procedure Partition_Sort (Lo, Hi : Positive; Low, High : Sort_Key)
      with
        Pre                =>
          Order'First = P'First
          and then Order'Last = P'Last
          and then Lo in P'Range
          and then Hi in P'Range
          and then Lo <= Hi
          and then Low <= High
          and then Permutation (Order, Rank)
          and then (for all I in Lo .. Hi => P (Order (I)) in Low .. High),
        Post               =>
          Permutation (Order, Rank)
          and then (for all I in P'Range =>
                      (if I not in Lo .. Hi
                       then Order (I) = Order'Old (I)
                       else P (Order (I)) in Low .. High))
          and then Sorted (P, Order, Lo, Hi),
        Subprogram_Variant => (Decreases => High - Low)
      is
         Mid       : constant Sort_Key := Low + (High - Low) / 2;
         Last_Left : Natural := Lo - 1;
      begin
         if Lo = Hi or else Low = High then
            return;
         end if;
         for I in Lo .. Hi loop
            pragma Loop_Invariant (Permutation (Order, Rank));
            pragma Loop_Invariant (Last_Left in Lo - 1 .. I - 1);
            pragma
              Loop_Invariant
                (for all J in P'Range =>
                   (if J not in Lo .. Hi
                    then Order (J) = Order'Loop_Entry (J)
                    elsif J <= Last_Left
                    then P (Order (J)) in Low .. Mid
                    elsif J < I
                    then P (Order (J)) in Mid + 1 .. High
                    else P (Order (J)) in Low .. High));
            if P (Order (I)) <= Mid then
               Last_Left := Last_Left + 1;
               Swap (Order, Rank, Last_Left, I);
            end if;
         end loop;
         if Last_Left >= Lo then
            Partition_Sort (Lo, Last_Left, Low, Mid);
         end if;
         if Last_Left < Hi then
            Partition_Sort (Last_Left + 1, Hi, Mid + 1, High);
         end if;
      end Partition_Sort;
   begin
      Order := [for I in Order'Range => I];
      Rank := [for I in Rank'Range => I];
      if P'Length > 1 then
         Partition_Sort (P'First, P'Last, Sort_Key'First, Sort_Key'Last);
      end if;
   end Sort;
end Geometry.Ordering;
