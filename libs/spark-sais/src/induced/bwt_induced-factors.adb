with BWT.Factorizations; use BWT.Factorizations;
with BWT.Words;          use BWT.Words;

package body BWT_Induced.Factors
  with SPARK_Mode
is
   use BWT;
   procedure Close_Partition (Before, After : Numbers; First, Last : Positive)
   is
   begin
      null;
   end Close_Partition;

   procedure Neighbors (Ends : Numbers; Rows : BWT.Table; P : Positive) is
   begin
      null;
   end Neighbors;

   function Rows_Of (Ends : Numbers) return Table is
      N     : constant Natural := Ends'Length;
      Rows  : Table (1 .. N) := (others => (1, 1, 0));
      First : Positive := 1;
   begin
      while First <= N loop
         pragma Loop_Invariant (First <= N + 1);
         pragma Loop_Invariant (if First <= N then Ends (First) > 0);
         pragma
           Loop_Invariant
             (for all P in 1 .. First - 1 =>
                Valid (Rows (P), N)
                and then Rows (P).First + Rows (P).Offset = P
                and then Rows (P).First + Rows (P).Length <= First
                and then Ends (P)
                         = (if Rows (P).Offset = 0
                            then P + Rows (P).Length - 1
                            else 0)
                and then (for all Q in
                            Rows (P).First
                            .. Rows (P).First + Rows (P).Length - 1 =>
                            Rows (Q).First = Rows (P).First
                            and then Rows (Q).Length = Rows (P).Length));
         pragma Loop_Variant (Increases => First);
         declare
            Last : constant Positive := Ends (First);
         begin
            for P in First .. Last loop
               Rows (P) := (First, Last - First + 1, P - First);
               pragma
                 Loop_Invariant
                   (for all Q in First .. P =>
                      Rows (Q) = (First, Last - First + 1, Q - First));
            end loop;
            First := Last + 1;
         end;
      end loop;
      return Rows;
   end Rows_Of;

   procedure Unique (Ends : Numbers; A, B : Table) is
   begin
      for P in 1 .. Ends'Length loop
         declare
            F : constant Positive := A (P).First;
            G : constant Positive := B (P).First;
         begin
            pragma Assert (A (F).Offset = 0 and then B (G).Offset = 0);
            if F < G then
               pragma Assert (A (G).Offset > 0);
               pragma Assert (Ends (G) = 0 and then Ends (G) > 0);
            elsif G < F then
               pragma Assert (B (F).Offset > 0);
               pragma Assert (Ends (F) = 0 and then Ends (F) > 0);
            end if;
            pragma Assert (F = G);
            pragma Assert (A (P) = B (P));
         end;
         pragma Loop_Invariant (for all Q in 1 .. P => A (Q) = B (Q));
      end loop;
   end Unique;

   procedure Shape_From_Rows (S : String; Ends : Numbers; Rows : Table)
   with
     Ghost,
     Pre  =>
       Supported (S)
       and then Lyndon_Factorization (S, Rows)
       and then Matches (Ends, Rows),
     Post => Shape (Ends);
   procedure Shape_From_Rows (S : String; Ends : Numbers; Rows : Table) is
   begin
      for P in Ends'Range loop
         if Ends (P) /= 0 and then Ends (P) < Ends'Last then
            declare
               Q : constant Positive := Ends (P) + 1;
            begin
               if Rows (Q).First < Q then
                  pragma Assert (Rows (Q).First <= Ends (P));
                  pragma Assert (Rows (Ends (P)).First = Rows (Q).First);
                  pragma Assert (Rows (Ends (P)).Length = Rows (Q).Length);
                  pragma Assert (False);
               end if;
            end;
         end if;
         pragma
           Loop_Invariant
             (for all Q in Ends'First .. P =>
                (if Ends (Q) /= 0
                 then
                   Ends (Q) in Q .. Ends'Last
                   and then (for all R in Q + 1 .. Ends (Q) => Ends (R) = 0)
                   and then (if Ends (Q) < Ends'Last
                             then Ends (Ends (Q) + 1) > 0)));
      end loop;
   end Shape_From_Rows;

   function Ends_Of (S : String) return Numbers is
      pragma
        Annotate
          (GNATprove,
           Hide_Info,
           "Expression_Function_Body",
           Prefix_Factorization);

      Ends : Numbers (1 .. S'Length) := (others => 0);
      Rows : Table (1 .. S'Length) := (others => (1, 1, 0))
      with Ghost;
      I    : Positive := 1;
      J, K : Positive;
      Size : Positive;
      --  The text from I agrees with the previous factor for Dom letters and
      --  then falls below it, so no later factor can exceed that one.
      Dom  : Natural := 0
      with Ghost;

      procedure Emit (Rows : in out Table; I, Size : Positive)
      with
        Ghost,
        Pre  =>
          Rows'Last <= Max_Length
          and then I in Rows'Range
          and then Size <= Rows'Last - I + 1,
        Post =>
          (for all P in Rows'Range =>
             (if P in I .. I + Size - 1
              then Rows (P) = (I, Size, P - I)
              else Rows (P) = Rows'Old (P)));

      procedure Emit (Rows : in out Table; I, Size : Positive) is
      begin
         for Offset in 0 .. Size - 1 loop
            Rows (I + Offset) := (I, Size, Offset);
            pragma
              Loop_Invariant
                (for all P in Rows'Range =>
                   (if P in I .. I + Offset
                    then Rows (P) = (I, Size, P - I)
                    else Rows (P) = Rows'Loop_Entry (P)));
         end loop;
      end Emit;
   begin
      Empty_Prefix (S, Rows);
      while I <= S'Length loop
         pragma Loop_Invariant (I <= S'Length + 1);
         pragma Loop_Invariant (Prefix_Factorization (S, Rows, I));
         pragma
           Loop_Invariant
             (for all P in Ends'Range =>
                (if P < I
                 then
                   Valid (Rows (P), S'Length)
                   and then Ends (P)
                            = (if Rows (P).Offset = 0
                               then P + Rows (P).Length - 1
                               else 0)
                 else Ends (P) = 0));
         pragma
           Loop_Invariant
             (if I > 1
                then
                  Dominated
                    (S, I, Rows (I - 1).First, Rows (I - 1).Length, Dom));
         pragma Loop_Variant (Increases => I);
         J := I + 1;
         K := I;
         --  S (I .. J - 1) repeats the Lyndon word S (I .. I + J - K - 1).
         while J <= S'Length and then S (K) <= S (J) loop
            pragma Loop_Invariant (I <= K and then K < J);
            pragma Loop_Invariant (J in I + 1 .. S'Length + 1);
            pragma Loop_Invariant (Lyndon (S, I, J - K));
            pragma Loop_Invariant (Periodic (S, I, J, J - K));
            pragma Loop_Variant (Increases => J);
            if S (K) < S (J) then
               Lyndon_Extend (S, I, J, J - K);
               K := I;
            else
               K := K + 1;
            end if;
            J := J + 1;
         end loop;
         Size := J - K;
         pragma Assert (J > S'Length or else S (J - Size) > S (J));
         declare
            Run_Start : constant Positive := I
            with Ghost;
         begin
            if I > 1 then
               Dominated_Less
                 (S, I, Rows (I - 1).First, Rows (I - 1).Length, Dom, Size);
            end if;
            while I <= K loop
               pragma Loop_Invariant (I in Run_Start .. K + Size);
               pragma Loop_Invariant (I <= S'Length + 1);
               pragma Loop_Invariant (Prefix_Factorization (S, Rows, I));
               pragma
                 Loop_Invariant
                   (for all P in Ends'Range =>
                      (if P < I
                       then
                         Valid (Rows (P), S'Length)
                         and then Ends (P)
                                  = (if Rows (P).Offset = 0
                                     then P + Rows (P).Length - 1
                                     else 0)
                       else Ends (P) = 0));
               pragma Loop_Invariant (Lyndon (S, I, Size));
               pragma
                 Loop_Invariant
                   (if I > 1
                      then
                        Lex_LE
                          (S,
                           I,
                           Size,
                           Rows (I - 1).First,
                           Rows (I - 1).Length));
               pragma
                 Loop_Invariant
                   (if I > Run_Start
                      then
                        Rows (I - 1).First = I - Size
                        and then Rows (I - 1).Length = Size);
               pragma Loop_Variant (Increases => I);
               declare
                  Old : constant Table := Rows
                  with Ghost;
               begin
                  Emit (Rows, I, Size);
                  Ends (I) := I + Size - 1;
                  Extend_Prefix (S, Old, Rows, I, Size);
               end;
               I := I + Size;
               if I <= K then
                  pragma Assert (Same (S, I - Size, I, Size));
                  Lyndon_Same (S, I - Size, I, Size);
                  Lex_Total (S, I, Size, I - Size, Size);
               end if;
            end loop;
            pragma Assert (I > Run_Start);
            Dom := J - I;
            pragma Assert (Same (S, I, I - Size, Dom));
         end;
      end loop;
      Spec_Form (S, Rows);
      declare
         Canonical : constant Table := BWT.Bijective.Factor_Rotations (S)
         with Ghost;
      begin
         BWT.Factorizations.Unique (S, Rows, Canonical);
         pragma Assert (Matches (Ends, Canonical));
         Shape_From_Rows (S, Ends, Canonical);
      end;
      return Ends;
   end Ends_Of;

end BWT_Induced.Factors;
