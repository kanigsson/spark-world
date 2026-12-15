package body Transitions
  with SPARK_Mode
is
   procedure Interpret (P : Program; Last_Source : Index; V : in out Values) is
   begin
      V (0) := False;
      for I in Last_Source + 1 .. P'Last loop
         V (I) :=
           (if P (I).Op = Both
            then Read (V, P (I).X) and Read (V, P (I).Y)
            else Read (V, P (I).X) or Read (V, P (I).Y));
         pragma
           Loop_Invariant
             (for all J in 1 .. Last_Source => V (J) = V'Loop_Entry (J));
         pragma Loop_Invariant (for all J in 0 .. I => Computes (P, V, J));
      end loop;
   end Interpret;

   procedure Compile (P : Program; Last_Source : Index; G : out Network) is
   begin
      G := [others => (0, 0)];
      for I in Last_Source + 1 .. P'Last loop
         G (I) :=
           (Encode (P, P (I).X, P (I).Op = Either),
            Encode (P, P (I).Y, P (I).Op = Either));
         pragma
           Loop_Invariant
             (for all J in Last_Source + 1 .. I => Translation (P, G (J), J));
      end loop;
   end Compile;

   function Convert (P : Program; V : Values) return Values is
      W : Values (P'Range) := [others => False];
   begin
      for I in P'Range loop
         W (I) := V (I) xor (P (I).Op = Either);
         pragma
           Loop_Invariant
             (for all J in 0 .. I => W (J) = (V (J) xor (P (J).Op = Either)));
      end loop;
      return W;
   end Convert;

   procedure Correspondence
     (P           : Program;
      Last_Source : Index;
      G           : Network;
      V, W        : Values;
      I           : Index;
      Observation : Ref)
   is
      procedure Operand (R : Ref; Flip : Boolean)
      with
        Pre  =>
          R / 2 in P'Range
          and then R / 2 in V'Range
          and then R / 2 in W'Range
          and then W (R / 2) = (V (R / 2) xor (P (R / 2).Op = Either)),
        Post => Read (W, Encode (P, R, Flip)) = (Read (V, R) xor Flip)
      is
      begin
         pragma Assert (W (R / 2) = (V (R / 2) xor (P (R / 2).Op = Either)));
      end Operand;
   begin
      Operand (P (I).X, P (I).Op = Either);
      Operand (P (I).Y, P (I).Op = Either);
      Operand (Observation, False);
      pragma Assert (W (I) = (V (I) xor (P (I).Op = Either)));
   end Correspondence;

   procedure Close_Step
     (P : in out Program; Live : Index; Admitted, Failure, Hit : Ref) is
   begin
      P (P'Last - 2) := (Both, 2 * Live, Admitted);
      P (P'Last - 1) := (Both, 2 * (P'Last - 2), Negate (Failure));
      P (P'Last) := (Both, 2 * (P'Last - 2), Hit);
   end Close_Step;

   function Lower (P : Program; F : Field) return Field is
      R : Field (F'Range) := [others => 0];
   begin
      for J in F'Range loop
         R (J) := Encode (P, F (J));
         pragma Loop_Invariant (Fits (R, P'Last));
         pragma
           Loop_Invariant
             (for all I in F'First .. J => R (I) = Encode (P, F (I)));
      end loop;
      return R;
   end Lower;

   procedure Step_Equivalence
     (P                      : Program;
      G                      : Network;
      V, W                   : Values;
      Live                   : Index;
      Admitted, Failure, Hit : Ref;
      Observations           : Field)
   is
      Physical : constant Field := Lower (P, Observations);
   begin
      pragma Assert (Read (V, Negate (Failure)) /= Read (V, Failure));
      if Step (P, V, Live) then
         pragma Assert (Computes (P, V, P'Last - 2));
         pragma Assert (V (P'Last - 2) = (V (Live) and Read (V, Admitted)));
         pragma Assert (Computes (P, V, P'Last - 1));
         pragma
           Assert
             (V (P'Last - 1) = (V (P'Last - 2) and not Read (V, Failure)));
         pragma Assert (Computes (P, V, P'Last));
         pragma Assert (V (P'Last) = (V (P'Last - 2) and Read (V, Hit)));
         pragma
           Assert
             (V (P'Last - 1) = W (P'Last - 1) and V (P'Last) = W (P'Last));
      end if;
      for I in Live + 1 .. P'Last loop
         Correspondence (P, Live, G, V, W, I, 0);
         pragma
           Loop_Invariant
             (for all J in Live + 1 .. I =>
                Computes (P, V, J) = Satisfies (G, W, J));
      end loop;
      for I in Observations'Range loop
         Correspondence (P, Live, G, V, W, P'Last, Observations (I));
         pragma
           Loop_Invariant
             (for all J in Observations'First .. I =>
                Read (V, Observations (J)) = Read (W, Physical (J)));
      end loop;
   end Step_Equivalence;
end Transitions;
