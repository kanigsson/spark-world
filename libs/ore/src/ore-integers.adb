package body Ore.Integers
  with SPARK_Mode
is
   function Read (Text : String; Base : Radix := 10) return Read_Result is
      Neg  : constant Boolean := Is_Negative (Text);
      Skip : constant Natural := Boolean'Pos (Has_Sign (Text));
      R    : Read_Result := (Ok, 0);
   begin
      if Text'Length <= Skip then
         return (Empty, Skip);
      end if;
      for I in Text'First + Skip .. Text'Last loop
         pragma
           Loop_Invariant
             (Static =>
                R = Prefix (Text (Text'First + Skip .. I - 1), Neg, Base));
         R := Append (R, Text (I), I - (Text'First + Skip), Neg, Base);
      end loop;
      if R.Status = Ok then
         return (Ok, (if Neg then R.Value else -R.Value));
      end if;
      return
        (Status => Failure'(R.Status), Error_Offset => R.Error_Offset + Skip);
   end Read;

   --  Lower bound on the quotient at each output position. Processing
   --  the base-two case suffices for every supported radix.
   function Bound (I : Positive) return Number
   is (if I = Max_Length then Number'First else Bound (I + 1) / 2)
   with
     Ghost              => Static,
     Pre                => I <= Max_Length,
     Subprogram_Variant => (Increases => I);

   procedure Width_Suffices with Ghost => Static, Post => Bound (1) = 0 is
      V : Number := Number'First;
   begin
      --  Four divisions per iteration keep the proof loop small enough
      --  to unroll on a 64-bit target.
      for I in reverse 1 .. Number'Size / 4 loop
         V := V / 2;
         pragma Assert (V = Bound (4 * I));
         V := V / 2;
         pragma Assert (V = Bound (4 * I - 1));
         V := V / 2;
         pragma Assert (V = Bound (4 * I - 2));
         V := V / 2;
         pragma Assert (V = Bound (4 * I - 3));
      end loop;
   end Width_Suffices;

   --  One division step is inverted by appending its remainder. This
   --  includes the boundary where a negated magnitude would overflow.
   procedure Recombine
     (N        : Number;
      C        : Character;
      Base     : Radix;
      Negative : Boolean;
      Offset   : Natural)
   with
     Ghost => Static,
     Pre   =>
       N in (if Negative then Number'First else -Number'Last) .. 0
       and then Characters.Value (C, Base) = Integer (-(N rem Number (Base))),
     Post  =>
       Append ((Ok, N / Number (Base)), C, Offset, Negative, Base) = (Ok, N)
   is
      B       : constant Number := Number (Base);
      D       : constant Number := -(N rem B);
      Minimum : constant Number :=
        (if Negative then Number'First else -Number'Last);
   begin
      pragma Assert (N / B * B = N + D);
      pragma Assert (N / B >= (Minimum + D) / B);
   end Recombine;

   function Image (N : Number; Base : Radix := 10) return String is
      B     : constant Number := Number (Base);
      Text  : String (1 .. Max_Length) := [others => '0'];
      First : Positive;
      Rest  : Number := (if N > 0 then -N else N);
      --  Keep the quotient at each digit for the forward proof below.
      type Steps is array (1 .. Max_Length) of Number;
      Q     : Steps := [others => 0]
      with Ghost => Static;
   begin
      Width_Suffices;
      for I in reverse 2 .. Max_Length loop
         pragma
           Loop_Invariant
             (Rest in (if N < 0 then Number'First else -Number'Last) .. 0);
         pragma Loop_Invariant (Rest /= 0 or else I = Max_Length);
         pragma Loop_Invariant (N /= 0 or else (I = Max_Length and Rest = 0));
         pragma
           Loop_Invariant
             (Static =>
                (if I = Max_Length
                 then Rest = (if N > 0 then -N else N)
                 else
                   Rest = Q (I + 1) / B
                   and Q (Max_Length) = (if N > 0 then -N else N)));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in I + 1 .. Max_Length =>
                   Q (J) in (if N < 0 then Number'First else -Number'Last) .. 0
                   and then (if J < Max_Length then Q (J) = Q (J + 1) / B)
                   and then Text (J) in '0' .. '9' | 'a' .. 'z'
                   and then Characters.Value (Text (J), Base)
                            = Integer (-(Q (J) rem B))));
         pragma Loop_Invariant (Static => Rest >= Bound (I));
         Q (I) := Rest;
         Text (I) := Characters.Symbol (Natural (-(Rest rem B)));
         First := I;
         Rest := Rest / B;
         pragma Assert (Static => Rest >= Bound (I - 1));
         exit when Rest = 0;
      end loop;

      pragma Assert (Rest = 0);
      --  Reading each prefix recovers its saved quotient.
      for I in First .. Max_Length loop
         Recombine (Q (I), Text (I), Base, N < 0, I - First);
         pragma
           Assert (Static => Q (I) / B = (if I = First then 0 else Q (I - 1)));
         pragma
           Assert
             (Static =>
                Prefix (Text (First .. I - 1), N < 0, Base) = (Ok, Q (I) / B));
         pragma
           Loop_Invariant
             (Static => Prefix (Text (First .. I), N < 0, Base) = (Ok, Q (I)));
      end loop;

      pragma
        Assert
          (Static =>
             Prefix (Text (First .. Max_Length), N < 0, Base)
             = (Ok, (if N > 0 then -N else N)));
      pragma Assert (Characters.Value (Text (First), Base) >= 0);
      if N < 0 then
         First := First - 1;
         Text (First) := '-';
         pragma
           Assert
             (Static =>
                Prefix (Text (First + 1 .. Max_Length), True, Base) = (Ok, N));
      end if;
      return Text (First .. Max_Length);
   end Image;
end Ore.Integers;
