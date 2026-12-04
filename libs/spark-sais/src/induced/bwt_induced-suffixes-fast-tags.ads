private package BWT_Induced.Suffixes.Fast.Tags
  with SPARK_Mode
is
   Flag : constant := BWT.Max_Length;
   subtype Position is Natural range 0 .. Flag - 1;
   subtype Row is Natural range 0 .. 2 * Flag - 1;

   function Store (P : Position; Skip : Boolean) return Row
   with Inline, Post => Store'Result = (if Skip then Flag + P else P);

   function Toggle (V : Row) return Row
   with
     Inline,
     Post => Toggle'Result = (if V < Flag then V + Flag else V - Flag);

   function Payload (V : Row) return Position
   with Inline, Post => Payload'Result = (if V < Flag then V else V - Flag);
end BWT_Induced.Suffixes.Fast.Tags;
