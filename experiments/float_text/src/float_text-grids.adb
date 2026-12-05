with Float_Text.Arithmetic; use Float_Text.Arithmetic;

package body Float_Text.Grids
  with SPARK_Mode
is
   function Pick (W : Window) return Bits
   with
     Pre  => W.Low in 1 .. W.High and W.High <= 10**18 and W.Twice <= 2**62,
     Post => Nearest (W, Pick'Result)
   is
      C       : constant Bits := W.Twice / 2;
      Up      : constant Boolean :=
        W.Twice mod 2 = 1 and then (not W.Integral or C mod 2 = 1);
      Rounded : constant Bits := C + Boolean'Pos (Up);
   begin
      return Bits'Max (W.Low, Bits'Min (W.High, Rounded));
   end Pick;

   procedure Refine (W : Window; C : Bits)
   with
     Ghost,
     Pre  => C in Coarser (W).Low .. Coarser (W).High,
     Post =>
       C * 10 in W.Low .. W.High
       and then Exact.Words.To_Big_Integer (C * 10)
                = Exact.Words.To_Big_Integer (C) * 10
   is
      use Exact.Words;
   begin
      pragma Assert (C <= W.High / 10);
      pragma
        Assert (To_Big_Integer (W.High / 10) = To_Big_Integer (W.High) / 10);
      pragma
        Assert (To_Big_Integer (W.Low / 10) = To_Big_Integer (W.Low) / 10);
      pragma
        Assert (To_Big_Integer (W.Low mod 10) = To_Big_Integer (W.Low) mod 10);
      pragma Assert (To_Big_Integer (C) * 10 <= To_Big_Integer (W.High));
      pragma Assert (To_Big_Integer (C) * 10 >= To_Big_Integer (W.Low));
   end Refine;
   procedure Lift (W : Window; N : Places_Removed; C : Bits)
   with
     Ghost,
     Pre                =>
       W.High <= 10**18
       and then C in At_Level (W, N).Low .. At_Level (W, N).High,
     Post               =>
       (declare
          X : constant Exact.Big.Valid_Big_Integer :=
            Exact.Words.To_Big_Integer (C) * Exact.Big.Big_Integer'(10)**N;
        begin
          X >= Exact.Words.To_Big_Integer (W.Low)
          and then X <= Exact.Words.To_Big_Integer (W.High)),
     Subprogram_Variant => (Decreases => N)
   is
   begin
      if N > 0 then
         declare
            Previous : constant Window := At_Level (W, N - 1);
         begin
            Refine (Previous, C);
            Lift (W, N - 1, C * 10);
            pragma
              Assert
                (Exact.Big.Big_Integer'(10)**N
                   = 10 * Exact.Big.Big_Integer'(10)**(N - 1));
            pragma
              Assert
                (Exact.Words.To_Big_Integer (C) * Exact.Big.Big_Integer'(10)**N
                   = Exact.Words.To_Big_Integer (C * 10)
                     * Exact.Big.Big_Integer'(10)**(N - 1));
            pragma
              Assert
                (Exact.Words.To_Big_Integer (C * 10)
                   * Exact.Big.Big_Integer'(10)**(N - 1)
                   >= Exact.Words.To_Big_Integer (W.Low));
         end;
      else
         pragma Assert (At_Level (W, N) = W);
         pragma Assert (C in W.Low .. W.High);
         pragma Assert (Exact.Big.Big_Integer'(10)**N = 1);
         pragma
           Assert
             (Exact.Words.To_Big_Integer (C)
                >= Exact.Words.To_Big_Integer (W.Low));
      end if;
   end Lift;

   procedure Lift_Choice (W : Window; D : Choice) is
      Final : constant Window := At_Level (W, D.Removed);
   begin
      if D.Coefficient = 10**18 then
         pragma Assert (Final.High = D.Coefficient);
         pragma Assert (Nonempty (Coarser (Final)));
      end if;
      Lift (W, D.Removed, D.Coefficient);
   end Lift_Choice;

   function Select_Coefficient (W : Window) return Choice is
      Current : Window := W;
      N       : Places_Removed := 0;
   begin
      loop
         pragma Loop_Invariant (Current = At_Level (W, N));
         pragma
           Loop_Invariant
             (Current.Low in 1 .. Current.High and Current.High <= 10**18);
         pragma Loop_Invariant (Current.High <= Bound (18 - N));
         pragma Loop_Invariant (Current.Twice <= 2**62);
         pragma Loop_Variant (Decreases => Current.High);
         declare
            Next : constant Window := Coarser (Current);
         begin
            exit when not Nonempty (Next);
            pragma Assert (N < 18);
            Next_Bound (17 - N);
            pragma Assert (Bound (18 - N) / 10 = Bound (17 - N));
            pragma Assert (Next.High <= Bound (18 - N) / 10);
            Current := Next;
            N := N + 1;
         end;
      end loop;
      return (Pick (Current), N);
   end Select_Coefficient;
end Float_Text.Grids;
