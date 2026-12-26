package body Drafts
  with SPARK_Mode
is
   procedure Pack
     (Base : Digest;
      B    : Text;
      N    : Length;
      S    : Selection;
      CRLF : Boolean;
      Raw  : in out Codec.Bytes;
      Size : out Natural)
   is
      H : constant String := Header (Base, S);
   begin
      Size := H'Length;
      Raw (1 .. Size) := H;
      Codec.Encode (B, N, CRLF, Raw, Size);
   end Pack;

   procedure Unpack
     (Raw   : Codec.Bytes;
      Size  : Natural;
      B     : out Text;
      N     : out Length;
      S     : out Selection;
      CRLF  : out Boolean;
      Error : out Codec.Status;
      Good  : out Boolean)
   is
      H : constant Metadata := Parse (Raw, Size);
   begin
      Codec.Decode (Raw (H.Size + 1 .. Size), B, N, CRLF, Error);
      S := H.S;
      Good := Error = Codec.OK and Usable (H, N);
   end Unpack;
end Drafts;
