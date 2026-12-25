package body Regexp_Alphabets
  with SPARK_Mode
is
   function Lookup (M : Bank; Last : State_Id; X : Frontier) return Natural is
   begin
      if X'Last = 0 then
         for I in 0 .. Last loop
            if Identical (M (I, 0), X (0)) then
               return I;
            end if;
         end loop;
      else
         for I in 0 .. Last loop
            if (for all B in X'Range => Identical (M (I, B), X (B))) then
               return I;
            end if;
         end loop;
      end if;
      return Last + 1;
   end Lookup;

   procedure Put (M : in out Bank; I : State_Id; X : Frontier) is
   begin
      for B in X'Range loop
         M (I, B) := X (B);
         pragma
           Loop_Invariant
             (Static => (for all K in 0 .. B => Identical (M (I, K), X (K))));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in 0 .. I - 1 =>
                   (for all K in X'Range =>
                      Identical (M (J, K), M'Loop_Entry (J, K)))));
      end loop;
   end Put;

   function Partition (Code : Symbols) return Alphabet is
      Upper : constant Last_Chunk := Code'Length / Width;
      R     : Alphabet (Upper) :=
        (Upper, 0, [others => 0], [others => [others => Zero]]);
      X     : Frontier (0 .. Upper) := [others => Zero];
      K     : Natural;
   begin
      for C in Character loop
         pragma
           Loop_Invariant
             (if C = Character'First
                then R.Last = 0
                else R.Last < Character'Pos (C));
         pragma
           Loop_Invariant
             (Static =>
                (for all D in Character =>
                   (if D < C
                    then
                      R.Map (D) <= R.Last
                      and then Same
                                 (View (R.Value, R.Map (D)),
                                  Column (Code, D)))));
         for B in X'Range loop
            X (B) := Letters (Code, C, B);
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in 0 .. B =>
                      Identical (X (J), Letters (Code, C, J))));
         end loop;
         pragma Assert (Static => Same (X, Column (Code, C)));
         if C = Character'First then
            K := 0;
            Put (R.Value, 0, X);
         else
            K := Lookup (R.Value, R.Last, X);
            if K > R.Last then
               R.Last := K;
               Put (R.Value, K, X);
            end if;
         end if;
         R.Map (C) := K;
         pragma Assert (Static => Same (View (R.Value, K), Column (Code, C)));
      end loop;
      return R;
   end Partition;
end Regexp_Alphabets;
