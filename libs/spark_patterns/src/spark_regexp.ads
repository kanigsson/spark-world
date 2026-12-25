--  Whole-string regular expressions and shell globs. A compiled value
--  owns its table. Assignment makes an independent copy.
with Regexp_Syntax;
with Regexp_Positions;
private with Regexp_Objects;

package Spark_Regexp
  with SPARK_Mode, Always_Terminates
is
   type Regexp is private
   with Default_Initial_Condition => (Static => not Initialized (Regexp));
   Error_In_Regexp : exception;

   function Initialized (R : Regexp) return Boolean
   with Ghost => Static;

   package Model
     with Ghost => Static
   is
      function Legal
        (Pattern : String; Glob, Case_Sensitive : Boolean) return Boolean
      is (Regexp_Syntax.Legal (Pattern, Glob, Case_Sensitive));

      function From_Pattern
        (R : Regexp; Pattern : String; Glob, Case_Sensitive : Boolean)
         return Boolean;

      function Accepts (R : Regexp; S : String) return Boolean
      with Pre => Initialized (R);

      --  This definition uses just the source tokens and the position
      --  recurrence. It does not refer to Parse, the DFA or its execution.
      function Language
        (Pattern, S : String; Glob, Case_Sensitive : Boolean) return Boolean
      is (Legal (Pattern, Glob, Case_Sensitive)
          and then Regexp_Positions.Language
                     (Regexp_Syntax.Reading (Pattern, Glob, Case_Sensitive),
                      S));

      procedure Lemma_Match
        (R : Regexp; Pattern, S : String; Glob, Case_Sensitive : Boolean)
      with
        Pre  =>
          Initialized (R)
          and then From_Pattern (R, Pattern, Glob, Case_Sensitive),
        Post => Accepts (R, S) = Language (Pattern, S, Glob, Case_Sensitive);
   end Model;

   function Compile
     (Pattern        : String;
      Glob           : Boolean := False;
      Case_Sensitive : Boolean := True) return Regexp
   with
     Side_Effects,
     Global            => null,
     Exceptional_Cases =>
       (Error_In_Regexp => not Model.Legal (Pattern, Glob, Case_Sensitive)),
     Post              =>
       (Static =>
          Model.Legal (Pattern, Glob, Case_Sensitive)
          and then Initialized (Compile'Result)
          and then Model.From_Pattern
                     (Compile'Result, Pattern, Glob, Case_Sensitive));

   function Match (S : String; R : Regexp) return Boolean
   with
     Side_Effects,
     Global            => null,
     Exceptional_Cases => (Constraint_Error => not Initialized (R)),
     Post              =>
       (Static =>
          Initialized (R) and then Match'Result = Model.Accepts (R, S));

private
   type Regexp is record
      Table : Regexp_Objects.Holder;
   end record;
end Spark_Regexp;
