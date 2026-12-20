--  Explicit enable and disable override a default. Auto defers the
--  decision until the caller supplies that default.

package Command_Choices
  with Pure, SPARK_Mode, Always_Terminates
is
   type Choice is (Never, Auto, Always);

   function Resolve (Setting : Choice; Default : Boolean) return Boolean
   is (case Setting is
         when Never  => False,
         when Auto   => Default,
         when Always => True);

   --  Strong Kleene logic. A decisive input overrides an unknown one.
   function "not" (X : Choice) return Choice
   is (case X is
         when Never  => Always,
         when Auto   => Auto,
         when Always => Never);
   function "and" (X, Y : Choice) return Choice
   is (Choice'Min (X, Y))
   with
     Post =>
       (for all D in Boolean =>
          Resolve ("and"'Result, D) = (Resolve (X, D) and Resolve (Y, D)));
   function "or" (X, Y : Choice) return Choice
   is (Choice'Max (X, Y))
   with
     Post =>
       (for all D in Boolean =>
          Resolve ("or"'Result, D) = (Resolve (X, D) or Resolve (Y, D)));

   function Valid (Text : String) return Boolean
   is (Text = "auto" or else Text = "always" or else Text = "never");
   function Value (Text : String) return Choice
   is (if Text = "auto" then Auto elsif Text = "always" then Always else Never)
   with Pre => Valid (Text);

   function Image (Setting : Choice) return String
   is (case Setting is
         when Never  => "never",
         when Auto   => "auto",
         when Always => "always")
   with Post => Valid (Image'Result) and then Value (Image'Result) = Setting;
end Command_Choices;
