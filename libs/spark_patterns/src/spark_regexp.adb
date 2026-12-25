with Regexp_Tables;

package body Spark_Regexp
  with SPARK_Mode
is
   package Tables renames Regexp_Tables;
   package Boxes renames Regexp_Objects;

   function Initialized (R : Regexp) return Boolean
   is (Boxes.Present (R.Table));

   package body Model
     with Annotate => (GNATprove, Unhide_Info, "Package_Body")
   is

      function From_Pattern
        (R : Regexp; Pattern : String; Glob, Case_Sensitive : Boolean)
         return Boolean
      is (Initialized (R)
          and then Legal (Pattern, Glob, Case_Sensitive)
          and then Tables.Compiled
                     (Boxes.Value (R.Table),
                      Regexp_Syntax.Reading (Pattern, Glob, Case_Sensitive)));

      function Accepts (R : Regexp; S : String) return Boolean
      is (Tables.Result (Boxes.Value (R.Table), S));

      procedure Lemma_Match
        (R : Regexp; Pattern, S : String; Glob, Case_Sensitive : Boolean) is
      begin
         Tables.Lemma_Language
           (Boxes.Value (R.Table),
            Regexp_Syntax.Reading (Pattern, Glob, Case_Sensitive),
            S);
      end Lemma_Match;
   end Model;

   function Compile
     (Pattern        : String;
      Glob           : Boolean := False;
      Case_Sensitive : Boolean := True) return Regexp
   is
      W : constant Regexp_Syntax.Sentence :=
        Regexp_Syntax.Parse (Pattern, Glob, Case_Sensitive);
   begin
      return R : Regexp do
         if not W.Valid then
            raise Error_In_Regexp with "invalid regular expression";
         end if;
         Regexp_Syntax.Lemma_Reading
           (Pattern, Glob, Case_Sensitive, Regexp_Syntax.Stream (W));
         Boxes.Store (R.Table, Tables.Build (W.Code (1 .. W.Length)));
      end return;
   end Compile;

   function Match (S : String; R : Regexp) return Boolean is
   begin
      if not Boxes.Present (R.Table) then
         raise Constraint_Error with "uninitialized regular expression";
      end if;
      return Boxes.Run (R.Table, S);
   end Match;
end Spark_Regexp;
