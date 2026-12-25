--  A proof client using only the public API. A quoted, non-NUL
--  string within this length bound always fits, even if every byte
--  is a control character requiring two bytes of code.
with Spark_Regpat; use Spark_Regpat;

procedure Verify_Quote (Str : String; Length : Natural)
with
  SPARK_Mode,
  Always_Terminates,
  Global => null,
  Pre    =>
    Str'Length <= Max_Program_Size / 2
    and then (for all C of Str => C /= ASCII.NUL)
    and then Model.Quote_Length (Str) = Long_Long_Integer (Length)
is
   E : String (1 .. Length);
   M : Match_Array (0 .. 1);
begin
   E := Quote (Str);
   Model.Lemma_Quote (Str, E, Str);
   Match (E, Str, M);
   pragma Assert (Static => Model.Occurs (Str, Str, 0));
   pragma
     Assert
       (Static =>
          M (0)
          = (Positive'Max (1, Str'First),
             Positive'Max (1, Str'First) - 1 + Str'Length));
   pragma Assert (Static => M (1) = No_Match);
end Verify_Quote;
