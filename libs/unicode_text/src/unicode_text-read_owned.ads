with Unicode_Text.Owned;

--  Query receives the active bytes as a one-based, read-only String.
--  Its result may depend on any valid UTF-8 input.

generic
   type Result_Type is private;
   with function Query (Bytes : String) return Result_Type;
function Unicode_Text.Read_Owned (S : Owned.Owned_String) return Result_Type
with
  SPARK_Mode,
  Post => (Static => Read_Owned'Result = Query (Owned.To_String (S)));
