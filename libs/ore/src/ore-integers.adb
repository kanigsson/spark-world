package body Ore.Integers
  with SPARK_Mode
is
   function Read (Text : String) return Read_Result is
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
             (Static => R = Prefix (Text (Text'First + Skip .. I - 1), Neg));
         R := Append (R, Text (I), I - (Text'First + Skip), Neg);
      end loop;
      if R.Status = Ok then
         return (Ok, (if Neg then R.Value else -R.Value));
      end if;
      return
        (Status => Failure'(R.Status), Error_Offset => R.Error_Offset + Skip);
   end Read;

   --  Lower bound on the quotient at each output position. Processing
   --  Width - 1 digits exhausts even Number'First, leaving room for '-'.
   function Bound (I : Positive) return Number
   is (if I = Max_Length then Number'First else Bound (I + 1) / 10)
   with
     Ghost              => Static,
     Pre                => I <= Max_Length,
     Subprogram_Variant => (Increases => I);

   procedure Width_Suffices with Ghost => Static, Post => Bound (1) = 0 is
      V : Number := Number'First;
   begin
      for I in reverse 1 .. Max_Length - 1 loop
         V := V / 10;
         pragma Assert (V = Bound (I));
      end loop;
   end Width_Suffices;

   function Image (N : Number) return String is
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
         pragma
           Loop_Invariant
             (Static =>
                (if I = Max_Length
                 then Rest = (if N > 0 then -N else N)
                 else
                   Rest = Q (I + 1) / 10
                   and Q (Max_Length) = (if N > 0 then -N else N)));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in I + 1 .. Max_Length =>
                   Q (J) in (if N < 0 then Number'First else -Number'Last) .. 0
                   and then (if J < Max_Length then Q (J) = Q (J + 1) / 10)
                   and then Characters.Value (Text (J))
                            = Integer (-(Q (J) rem 10))));
         pragma Loop_Invariant (Static => Rest >= Bound (I));
         Q (I) := Rest;
         Text (I) := Characters.Symbol (Natural (-(Rest rem 10)));
         First := I;
         Rest := Rest / 10;
         pragma Assert (Static => Rest >= Bound (I - 1));
         exit when Rest = 0;
      end loop;

      pragma Assert (Rest = 0);
      --  Reading each prefix recovers its saved quotient.
      for I in First .. Max_Length loop
         pragma
           Assert
             (Static => Q (I) / 10 = (if I = First then 0 else Q (I - 1)));
         pragma
           Loop_Invariant
             (Static => Prefix (Text (First .. I), N < 0) = (Ok, Q (I)));
      end loop;

      pragma
        Assert
          (Static =>
             Prefix (Text (First .. Max_Length), N < 0)
             = (Ok, (if N > 0 then -N else N)));
      pragma Assert (Text (First) in '0' .. '9');
      if N < 0 then
         First := First - 1;
         Text (First) := '-';
         pragma
           Assert
             (Static =>
                Prefix (Text (First + 1 .. Max_Length), True) = (Ok, N));
      end if;
      return Text (First .. Max_Length);
   end Image;
end Ore.Integers;
