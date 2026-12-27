package body SAT.Proofs
  with SPARK_Mode
is
   type Marks is array (Integer range <>) of Natural;

   function True_Clause
     (L : Literal_Array; E : End_Array; C : Positive; W : Assignment)
      return Boolean
   is (for some J in Start (E, C) .. E (C) => Holds (L (J), W))
   with
     Ghost,
     Pre =>
       W'First = 1
       and then W'Last >= 0
       and then Valid (W'Last, L, E)
       and then C <= E'Last;

   function Sound (F : Marks; Step : Positive; W : Assignment) return Boolean
   is (for all X in F'Range =>
         (if X /= 0 and then F (X) = Step then not Holds (X, W)))
   with
     Ghost,
     Pre =>
       W'First = 1
       and then W'Last in 0 .. Max_Variables
       and then F'First = -W'Last
       and then F'Last = W'Last;

   type Outcome is (Invalid, Unit, Conflict);

   function Refuted
     (L : Literal_Array; E : End_Array; N : Natural; Proof : Certificate)
      return Boolean
   is
      --  If the input has a model, W satisfies every accepted addition.
      --  While falsifying a candidate that W also falsifies, every mark
      --  must denote a literal false under W. A conflict rules this out.
      W        : constant Assignment (1 .. N) := Example (L, E, N)
      with Ghost;
      A        : Literal_Array renames Proof.Literals;
      B        : End_Array renames Proof.Ends;
      F        : Marks (-N .. N) := [others => 0];
      Prev     : Natural := 0;
      R        : Outcome;
      Possible : constant Boolean := Has_Model (L, E, N)
      with Ghost;
      --  All but possibly one distinct literal must be marked false.
      --  Repeated occurrences of the same unit are common in BMC.
      procedure Propagate
        (L       : Literal_Array;
         E       : End_Array;
         C, Step : Positive;
         Result  : out Outcome)
      with
        Pre  =>
          Valid (N, L, E)
          and then Valid (N, A, B)
          and then C <= E'Last
          and then Step <= Proof.Steps
          and then F'First = -N
          and then F'Last = N
          and then (for all X of F => X <= Step)
          and then (if Possible and then not True_Clause (A, B, Step, W)
                    then Sound (F, Step, W) and then True_Clause (L, E, C, W)),
        Post =>
          (for all X of F => X <= Step)
          and then (if Possible and then not True_Clause (A, B, Step, W)
                    then Result /= Conflict and then Sound (F, Step, W))
      is
         Candidate : Integer := 0;
      begin
         for J in Start (E, C) .. E (C) loop
            if F (L (J)) /= Step then
               if Candidate /= 0 and then Candidate /= L (J) then
                  Result := Invalid;
                  return;
               end if;
               Candidate := L (J);
            end if;
            pragma Loop_Invariant (Candidate in -N .. N);
            pragma
              Loop_Invariant
                (for all I in Start (E, C) .. J =>
                   F (L (I)) = Step or else L (I) = Candidate);
         end loop;
         if Candidate = 0 then
            Result := Conflict;
         else
            pragma
              Assert
                (if Sound (F, Step, W) and then True_Clause (L, E, C, W)
                   then Holds (Candidate, W));
            F (-Candidate) := Step;
            Result := Unit;
         end if;
      end Propagate;

   begin
      if not Valid (N, A, B)
        or else Proof.Steps = 0
        or else Proof.Last (Proof.Steps) /= Proof.Count
      then
         return False;
      end if;
      for S in B'Range loop
         pragma Loop_Invariant (for all X of F => X < S);
         pragma
           Loop_Invariant
             (if Possible
                then (for all I in 1 .. S - 1 => True_Clause (A, B, I, W)));
         if Proof.Last (S) <= Prev or else Proof.Last (S) > Proof.Count then
            return False;
         end if;
         --  A fresh stamp discards the preceding propagation trail in O(1).
         for J in Start (B, S) .. B (S) loop
            F (A (J)) := S;
            pragma Loop_Invariant (for all X of F => X <= S);
            pragma
              Loop_Invariant
                (if not True_Clause (A, B, S, W) then Sound (F, S, W));
         end loop;
         for K in Prev + 1 .. Proof.Last (S) loop
            declare
               C : constant Natural := Proof.Hints (K);
            begin
               if C in 1 .. E'Last then
                  Propagate (L, E, C, S, R);
               elsif C > E'Last and then C - E'Last < S then
                  Propagate (A, B, C - E'Last, S, R);
               else
                  return False;
               end if;
            end;
            if R = Invalid or else (R = Conflict) /= (K = Proof.Last (S)) then
               return False;
            end if;
            pragma Loop_Invariant (for all X of F => X <= S);
            pragma
              Loop_Invariant
                (if K < Proof.Last (S)
                     and then Possible
                     and then not True_Clause (A, B, S, W)
                   then Sound (F, S, W));
            pragma
              Loop_Invariant
                (if K = Proof.Last (S) and then Possible
                   then True_Clause (A, B, S, W));
         end loop;
         Prev := Proof.Last (S);
         if Start (B, S) > B (S) then
            return S = Proof.Steps;
         end if;
      end loop;
      return False;
   end Refuted;
end SAT.Proofs;
