with Float_Text.Exact;
--  Integer coordinates on a decimal grid. Twice is the floor of twice the
--  ideal coefficient. Integral distinguishes an exact tie from a positive tail.

private package Float_Text.Grids
  with SPARK_Mode, Always_Terminates
is
   type Window is record
      Low, High, Twice : Bits;
      Integral         : Boolean;
   end record;
   subtype Places_Removed is Natural range 0 .. 18;
   type Choice is record
      Coefficient : Bits;
      Removed     : Places_Removed;
   end record;

   function Coarser (W : Window) return Window
   is ((W.Low / 10 + Boolean'Pos (W.Low mod 10 /= 0),
        W.High / 10,
        W.Twice / 10,
        W.Integral and W.Twice mod 10 = 0));

   function At_Level (W : Window; N : Places_Removed) return Window
   is (if N = 0 then W else Coarser (At_Level (W, N - 1)))
   with Ghost, Subprogram_Variant => (Decreases => N);
   function Nonempty (W : Window) return Boolean
   is (W.Low <= W.High);

   --  Each inequality checks the midpoint towards the neighbouring integer
   --  inside the admissible window. At equality the even coefficient wins.
   function Nearest (W : Window; C : Bits) return Boolean
   is (C in W.Low .. W.High
       and then (C = W.Low
                 or else W.Twice > 2 * C - 1
                 or else (W.Twice = 2 * C - 1
                          and then (not W.Integral or C mod 2 = 0)))
       and then (C = W.High
                 or else W.Twice < 2 * C + 1
                 or else (W.Twice = 2 * C + 1
                          and then W.Integral
                          and then C mod 2 = 0)))
   with Ghost, Pre => W.Low >= 1 and W.High <= 10**18;

   function Is_Choice (W : Window; D : Choice) return Boolean
   is (declare
         Final : constant Window := At_Level (W, D.Removed);
       begin
         Final.Low in 1 .. Final.High
         and then Final.High <= 10**18
         and then not Nonempty (Coarser (Final))
         and then Nearest (Final, D.Coefficient))
   with Ghost;

   use type Exact.Big.Big_Integer;

   --  Restore the removed decimal places. The chosen numeral lies inside
   --  the original rounding window, including when several places were removed.
   procedure Lift_Choice (W : Window; D : Choice)
   with
     Ghost,
     Pre  =>
       W.Low in 1 .. W.High
       and then W.High <= 10**18
       and then Is_Choice (W, D),
     Post =>
       D.Coefficient in 1 .. 10**18 - 1
       and then (declare
                   X : constant Exact.Big.Valid_Big_Integer :=
                     Exact.Words.To_Big_Integer (D.Coefficient)
                     * Exact.Big.Big_Integer'(10)**D.Removed;
                 begin
                   X >= Exact.Words.To_Big_Integer (W.Low)
                   and then X <= Exact.Words.To_Big_Integer (W.High));

   function Select_Coefficient (W : Window) return Choice
   with
     Pre  => W.Low in 1 .. W.High and W.High <= 10**18 and W.Twice <= 2**62,
     Post => Is_Choice (W, Select_Coefficient'Result);
end Float_Text.Grids;
