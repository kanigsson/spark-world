--  Client proof. Only public SPARK declarations are available here.
with Spark_Regexp; use Spark_Regexp;

procedure Verify_Regexp (Pattern, S : String; Glob, Case_Sensitive : Boolean)
with
  SPARK_Mode,
  Always_Terminates,
  Global            => null,
  Exceptional_Cases =>
    (Error_In_Regexp => not Model.Legal (Pattern, Glob, Case_Sensitive))
is
   R     : Regexp;
   Found : Boolean;
begin
   R := Compile (Pattern, Glob, Case_Sensitive);
   declare
      Copy : constant Regexp := R;
   begin
      Found := Match (S, Copy);
      Model.Lemma_Match (Copy, Pattern, S, Glob, Case_Sensitive);
      pragma
        Assert
          (Static =>
             Found = Model.Language (Pattern, S, Glob, Case_Sensitive));
   end;
end Verify_Regexp;
