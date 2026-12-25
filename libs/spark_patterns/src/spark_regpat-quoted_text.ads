with Regpat_Quoting;
with Spark_Regpat.Compiler;
with Spark_Regpat.Selection;

private package Spark_Regpat.Quoted_Text
  with SPARK_Mode, Ghost => Static, Preelaborate, Always_Terminates
is
   procedure Prove (P : Pattern_Matcher; Str, Expression, Data : String)
   with
     Pre  =>
       Regpat_Quoting.Literal_Sequence (Str, Expression)
       and then Compiler.Compiled (P, Expression, No_Flags)
       and then Enabled (P),
     Post =>
       Selection.Answer (P, Data, -1, Positive'Last)
       = Model.All_Matches'
           (0 => Model.Find_Literal (Str, Data), others => No_Match);
end Spark_Regpat.Quoted_Text;
