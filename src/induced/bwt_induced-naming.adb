package body BWT_Induced.Naming
  with SPARK_Mode
is
   function Different_Block
     (Text : Symbols; P, Q, LP, LQ : Positive) return Boolean
   with
     Pre  =>
       P in Text'Range
       and then Q in Text'Range
       and then LP <= Text'Last - P + 1
       and then LQ <= Text'Last - Q + 1,
     Post => Different_Block'Result = not Same_Block (Text, P, Q, LP, LQ);

   function Different_Block
     (Text : Symbols; P, Q, LP, LQ : Positive) return Boolean
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
   begin
      if LP /= LQ then
         return True;
      end if;
      for J in 0 .. LP - 1 loop
         if Text (P + J) /= Text (Q + J) then
            return True;
         end if;
         pragma
           Loop_Invariant (for all K in 0 .. J => Text (P + K) = Text (Q + K));
      end loop;
      return False;
   end Different_Block;

   procedure Self (Text : Symbols; P, L : Positive)
   with
     Ghost,
     Pre  => P in Text'Range and then L <= Text'Last - P + 1,
     Post => Same_Block (Text, P, P, L, L);
   procedure Self (Text : Symbols; P, L : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
   begin
      null;
   end Self;

   procedure Common_Block (Text : Symbols; A, B, R, LA, LB, LR : Positive)
   with
     Ghost,
     Pre  =>
       A in Text'Range
       and then B in Text'Range
       and then R in Text'Range
       and then LA <= Text'Last - A + 1
       and then LB <= Text'Last - B + 1
       and then LR <= Text'Last - R + 1
       and then Same_Block (Text, A, R, LA, LR)
       and then Same_Block (Text, B, R, LB, LR),
     Post => Same_Block (Text, A, B, LA, LB);
   procedure Common_Block (Text : Symbols; A, B, R, LA, LB, LR : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
   begin
      pragma Assert (LA = LB);
      for J in 0 .. LA - 1 loop
         pragma
           Assert
             (Text (A + J) = Text (R + J)
                and then Text (B + J) = Text (R + J));
         pragma
           Loop_Invariant (for all K in 0 .. J => Text (A + K) = Text (B + K));
      end loop;
   end Common_Block;

   procedure Boundary (Text : Symbols; A, B, R, LA, LB, LR : Positive)
   with
     Ghost,
     Pre  =>
       A in Text'Range
       and then B in Text'Range
       and then R in Text'Range
       and then LA <= Text'Last - A + 1
       and then LB <= Text'Last - B + 1
       and then LR <= Text'Last - R + 1
       and then Same_Block (Text, A, R, LA, LR)
       and then not Same_Block (Text, B, R, LB, LR),
     Post => not Same_Block (Text, A, B, LA, LB);
   procedure Boundary (Text : Symbols; A, B, R, LA, LB, LR : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
   begin
      if Same_Block (Text, A, B, LA, LB) then
         for K in 0 .. LB - 1 loop
            pragma
              Assert
                (Text (A + K) = Text (B + K)
                   and then Text (A + K) = Text (R + K));
            pragma
              Loop_Invariant
                (for all J in 0 .. K => Text (B + J) = Text (R + J));
         end loop;
         pragma Assert (False);
      end if;
   end Boundary;

   procedure Name_LMS
     (Text   : Symbols;
      SA     : Numbers;
      M      : Natural;
      Names  : in out Numbers;
      Labels : out Natural)
   is
      Lengths         : constant Numbers := Names
      with Ghost;
      Reps            : Numbers (1 .. M) := (others => 0)
      with Ghost;
      Previous        : Natural := 0;
      Previous_Length : Natural := 0;
      procedure Prove_Equal with Ghost is
      begin
         for I in 1 .. M loop
            for J in I .. M loop
               if Names (SA (I)) = Names (SA (J)) then
                  Common_Block
                    (Text,
                     SA (I),
                     SA (J),
                     Reps (Names (SA (I))),
                     Lengths (SA (I)),
                     Lengths (SA (J)),
                     Lengths (Reps (Names (SA (I)))));
               end if;
               pragma
                 Loop_Invariant
                   (for all K in I .. J =>
                      (if Names (SA (I)) = Names (SA (K))
                       then
                         Same_Block
                           (Text,
                            SA (I),
                            SA (K),
                            Lengths (SA (I)),
                            Lengths (SA (K)))));
            end loop;
            pragma
              Loop_Invariant
                (for all Q in 1 .. I =>
                   (for all K in Q .. M =>
                      (if Names (SA (Q)) = Names (SA (K))
                       then
                         Same_Block
                           (Text,
                            SA (Q),
                            SA (K),
                            Lengths (SA (Q)),
                            Lengths (SA (K))))));
         end loop;
      end Prove_Equal;
   begin
      Labels := 0;
      for I in 1 .. M loop
         pragma Loop_Invariant (Labels < I and then (Labels = 0) = (I = 1));
         pragma Loop_Invariant (if I > 1 then Names (SA (I - 1)) = Labels);
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                Names (SA (J)) <= J
                and then Labels <= Names (SA (J)) + (I - 1 - J));
         pragma
           Loop_Invariant
             (for all J in 2 .. I - 1 =>
                (if Names (SA (J - 1)) /= Names (SA (J))
                 then
                   not Same_Block
                         (Text,
                          SA (J - 1),
                          SA (J),
                          Lengths (SA (J - 1)),
                          Lengths (SA (J)))));
         pragma Loop_Invariant ((Previous = 0) = (I = 1));
         pragma
           Loop_Invariant
             (if Previous /= 0
                then
                  Previous in Text'Range
                  and then Previous_Length = Lengths (Previous)
                  and then Previous_Length > 0);
         pragma
           Loop_Invariant
             (for all P in Names'Range =>
                (Names (P) = 0) = (Lengths (P) = 0)
                and then (if (for all J in 1 .. I - 1 => SA (J) /= P)
                          then Names (P) = Lengths (P)));
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 => Names (SA (J)) in 1 .. Labels);
         pragma Loop_Invariant (if Labels > 0 then Previous = Reps (Labels));
         pragma
           Loop_Invariant
             (for all L in 1 .. Labels =>
                Reps (L) in Text'Range and then Lengths (Reps (L)) > 0);
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                Same_Block
                  (Text,
                   SA (J),
                   Reps (Names (SA (J))),
                   Lengths (SA (J)),
                   Lengths (Reps (Names (SA (J))))));
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                (for all K in J .. I - 1 => Names (SA (J)) <= Names (SA (K))));
         declare
            P : constant Positive := SA (I);
            L : constant Positive := Names (P);
         begin
            pragma Assert (L = Lengths (P));
            if Previous = 0
              or else Different_Block (Text, P, Previous, L, Previous_Length)
            then
               if I > 1 then
                  Boundary
                    (Text,
                     SA (I - 1),
                     P,
                     Previous,
                     Lengths (SA (I - 1)),
                     L,
                     Previous_Length);
               end if;
               Labels := Labels + 1;
               Reps (Labels) := P;
               Previous := P;
               Previous_Length := L;
               Self (Text, P, L);
            end if;
            pragma Assert (Same_Block (Text, P, Previous, L, Previous_Length));
            Names (P) := Labels;
         end;
      end loop;
      Prove_Equal;
   end Name_LMS;
   function Find (SA : Numbers; M : Natural; P : Positive) return Positive
   with
     Ghost,
     Pre  =>
       SA'First = 1
       and then M <= SA'Length
       and then (for some I in 1 .. M => SA (I) = P),
     Post => Find'Result in 1 .. M and then SA (Find'Result) = P;
   function Find (SA : Numbers; M : Natural; P : Positive) return Positive is
   begin
      for I in 1 .. M loop
         if SA (I) = P then
            return I;
         end if;
         pragma Loop_Invariant (for all K in 1 .. I => SA (K) /= P);
      end loop;
      pragma Assert (False);
      return 1;
   end Find;

   procedure Equal_At
     (Text               : Symbols;
      Lengths, Names, SA : Numbers;
      M                  : Natural;
      P, Q               : Positive)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
      I : constant Positive := Find (SA, M, P);
      J : constant Positive := Find (SA, M, Q);
   begin
      if I <= J then
         pragma
           Assert
             (Same_Block (Text, SA (I), SA (J), Lengths (P), Lengths (Q)));
      else
         pragma
           Assert
             (Same_Block (Text, SA (J), SA (I), Lengths (Q), Lengths (P)));
      end if;
   end Equal_At;
end BWT_Induced.Naming;
