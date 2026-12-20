with Ore.Base64; use Ore.Base64;

procedure Base64_Round_Trip (Data : String; Final : Boolean)
with
  SPARK_Mode,
  Ghost => Static,
  Pre   => Data'Length in 1 .. 3 and then (Final or Data'Length = 3),
  Post  => Decode (Encode (Data), Final) = Data
is
   Q : constant Quartet := Encode (Data);
begin
   pragma Assert (Valid (Q, Final));
end Base64_Round_Trip;
