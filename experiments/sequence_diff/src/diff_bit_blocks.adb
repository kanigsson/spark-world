package body Diff_Bit_Blocks
  with SPARK_Mode
is
   function Spread (E, P : Word) return Word
   is ((((E and P) + P) xor P) or E);

   procedure Spread_Bit (E, P : Word; K : Bit_Index)
   with
     Ghost,
     Post =>
       Bit (Spread (E, P), K)
       = (Bit (E, K)
          or else (K > 0
                   and then Bit (P, K - 1)
                   and then Bit (Spread (E, P), K - 1)))
   is
   begin
      null;
   end Spread_Bit;

   procedure Update
     (Previous             : Differences;
      Equal                : Word;
      Carry                : Difference;
      Vertical, Horizontal : out Differences)
   is
      E      : constant Word := Equal or (if Carry < 0 then 1 else 0);
      X      : constant Word := Spread (E, Previous.Plus);
      V      : constant Word := Equal or Previous.Minus;
      HP, HN : Word;
      procedure Check_Cell (K : Bit_Index; Hor, Ver : Differences)
      with
        Ghost,
        Pre  =>
          Disjoint (Previous)
          and then Hor.Plus = (Previous.Minus or not (X or Previous.Plus))
          and then Hor.Minus = (Previous.Plus and X)
          and then HP
                   = (Interfaces.Shift_Left (Hor.Plus, 1)
                      or (if Carry > 0 then 1 else 0))
          and then HN
                   = (Interfaces.Shift_Left (Hor.Minus, 1)
                      or (if Carry < 0 then 1 else 0))
          and then Ver.Plus = (HN or not (V or HP))
          and then Ver.Minus = (HP and V),
        Post =>
          At_Bit (Hor, K)
          = Cell
              (At_Bit (Previous, K),
               (if K = 0 then Carry else At_Bit (Hor, K - 1)),
               Bit (Equal, K))
            - At_Bit (Previous, K)
          and then At_Bit (Ver, K)
                   = Cell
                       (At_Bit (Previous, K),
                        (if K = 0 then Carry else At_Bit (Hor, K - 1)),
                        Bit (Equal, K))
                     - (if K = 0 then Carry else At_Bit (Hor, K - 1))
      is
         Incoming : constant Difference :=
           (if K = 0 then Carry else At_Bit (Hor, K - 1));
      begin
         Spread_Bit (E, Previous.Plus, K);
         pragma Assert (Disjoint (Hor));
         pragma Assert (Bit (HP, K) = (Incoming > 0));
         pragma Assert (Bit (HN, K) = (Incoming < 0));
         pragma Assert (Bit (X, K) = (Bit (Equal, K) or else Bit (HN, K)));
         pragma Assert (Bit (Previous.Minus, K) = (At_Bit (Previous, K) < 0));
         pragma Assert (Bit (Previous.Plus, K) = (At_Bit (Previous, K) > 0));
         pragma
           Assert
             (Bit (Ver.Plus, K)
                = ((Incoming < 0)
                   or else (not Bit (Equal, K)
                            and then At_Bit (Previous, K) >= 0
                            and then Incoming <= 0)));
         pragma
           Assert
             (Bit (Ver.Minus, K)
                = ((Incoming > 0)
                   and then (Bit (Equal, K)
                             or else At_Bit (Previous, K) < 0)));
      end Check_Cell;
   begin
      Horizontal.Plus := Previous.Minus or not (X or Previous.Plus);
      Horizontal.Minus := Previous.Plus and X;
      HP :=
        Interfaces.Shift_Left (Horizontal.Plus, 1)
        or (if Carry > 0 then 1 else 0);
      HN :=
        Interfaces.Shift_Left (Horizontal.Minus, 1)
        or (if Carry < 0 then 1 else 0);
      Vertical := (HN or not (V or HP), HP and V);
      for K in Bit_Index loop
         Check_Cell (K, Horizontal, Vertical);
         pragma
           Loop_Invariant
             (for all I in 0 .. K =>
                At_Bit (Horizontal, I)
                = Cell
                    (At_Bit (Previous, I),
                     (if I = 0 then Carry else At_Bit (Horizontal, I - 1)),
                     Bit (Equal, I))
                  - At_Bit (Previous, I)
                and then At_Bit (Vertical, I)
                         = Cell
                             (At_Bit (Previous, I),
                              (if I = 0
                               then Carry
                               else At_Bit (Horizontal, I - 1)),
                              Bit (Equal, I))
                           - (if I = 0
                              then Carry
                              else At_Bit (Horizontal, I - 1)));
      end loop;
   end Update;
end Diff_Bit_Blocks;
