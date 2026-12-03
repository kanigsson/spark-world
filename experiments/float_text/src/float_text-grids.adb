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
