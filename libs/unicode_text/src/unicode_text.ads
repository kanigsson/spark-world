with SPARK.Strings.Unicode;

package Unicode_Text
  with SPARK_Mode
is
   subtype Code_Point is SPARK.Strings.Unicode.Code_Point;
   subtype Scalar_Value is SPARK.Strings.Unicode.Scalar_Value;
   use type Code_Point;

end Unicode_Text;
