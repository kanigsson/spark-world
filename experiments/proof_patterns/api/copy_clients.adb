package body Copy_Clients
  with SPARK_Mode
is
   procedure Read_Back
     (B      : in out Buffer;
      First  : Positive;
      S      : String;
      K      : Positive;
      Result : out Character) is
   begin
      Copy (B, First, S);
      Result := Element (B, K);
   end Read_Back;

   procedure Preserve
     (B : in out Buffer; First : Positive; S : String; K : Positive) is
   begin
      Copy (B, First, S);
   end Preserve;
end Copy_Clients;
