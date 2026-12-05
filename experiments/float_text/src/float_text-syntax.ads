--  Decimal grammar over offsets (numbers of characters consumed). An offset
--  can denote the end even for a String whose last index is Positive'Last.

package Float_Text.Syntax
  with SPARK_Mode, Pure, Always_Terminates
is
   function Digit_At (S : String; Pos : Natural) return Boolean
   is (Pos < S'Length and then S (S'First + Pos) in '0' .. '9');

   function After_Sign (S : String; Pos : Natural) return Natural
   is (if Pos < S'Length and then S (S'First + Pos) in '+' | '-'
       then Pos + 1
       else Pos)
   with Pre => Pos <= S'Length, Inline;

   function After_Digits (S : String; Pos : Natural) return Natural
   with
     Ghost,
     Pre  => Pos <= S'Length,
     Post =>
       After_Digits'Result in Pos .. S'Length
       and then (for all J in Pos .. After_Digits'Result - 1 =>
                   Digit_At (S, J))
       and then not Digit_At (S, After_Digits'Result);

   type Mantissa_Span is record
      Start, Whole, Frac, Last : Natural;
   end record
   with Ghost;

   function Mantissa (S : String) return Mantissa_Span
   is (declare
         Start : constant Natural := After_Sign (S, 0);
         Whole : constant Natural := After_Digits (S, Start);
         Point : constant Boolean :=
           Whole < S'Length and then S (S'First + Whole) = '.';
         Frac  : constant Natural := (if Point then Whole + 1 else Whole);
       begin
         (Start,
          Whole,
          Frac,
          (if Point then After_Digits (S, Frac) else Whole)))
   with Ghost;

   function All_Zero (S : String; First, Stop : Natural) return Boolean
   is (for all J in First .. Stop - 1 => S (S'First + J) = '0')
   with Ghost, Pre => First <= Stop and Stop <= S'Length;

   function Zero_Mantissa (S : String) return Boolean
   is (declare
         M : constant Mantissa_Span := Mantissa (S);
       begin
         All_Zero (S, M.Start, M.Whole) and All_Zero (S, M.Frac, M.Last))
   with Ghost;

   function Valid (S : String) return Boolean
   is (declare
         M : constant Mantissa_Span := Mantissa (S);
       begin
         (M.Whole > M.Start or else M.Last > M.Frac)
         and then (M.Last = S'Length
                   or else (S (S'First + M.Last) in 'e' | 'E'
                            and then (declare
                                        Exp : constant Natural :=
                                          After_Sign (S, M.Last + 1);
                                      begin
                                        Exp < S'Length
                                        and then After_Digits (S, Exp)
                                                 = S'Length))))
   with Ghost;
end Float_Text.Syntax;
