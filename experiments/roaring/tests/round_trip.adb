with Roaring;          use Roaring;
with Roaring.Portable; use Roaring.Portable;

-- A proof client using only the public API. The destination may already
-- contain arbitrary values, including ones outside the source set.

procedure Round_Trip (Source : Bitmap; Target : in out Bitmap)
with
  SPARK_Mode,
  Post => (for all X in Value => Contains (Target, X) = Contains (Source, X))
is
   Data    : constant Bytes := Encode (Source);
   Success : Boolean;
begin
   Decode (Data, Target, Success);
   pragma Assert (Success);
end Round_Trip;
