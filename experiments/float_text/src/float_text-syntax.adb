package body Float_Text.Syntax
  with SPARK_Mode
is
   function After_Digits (S : String; Pos : Natural) return Natural is
      I : Natural := Pos;
   begin
      while Digit_At (S, I) loop
         pragma Loop_Invariant (I in Pos .. S'Length);
         pragma Loop_Invariant (for all J in Pos .. I - 1 => Digit_At (S, J));
         pragma Loop_Variant (Increases => I);
         I := I + 1;
      end loop;
      return I;
   end After_Digits;
end Float_Text.Syntax;
