with Test_Checks; use Test_Checks;
with Test_Regexp;
with Test_Regpat;

procedure Test_Patterns is
begin
   Start ("spark_patterns", Stop_On_Fail => True);
   Test_Regexp;
   Test_Regpat;
   Report;
end Test_Patterns;
