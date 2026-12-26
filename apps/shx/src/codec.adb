package body Codec
  with SPARK_Mode
is
   procedure Decode
     (Data  : String;
      B     : out Text;
      N     : out Length;
      CRLF  : out Boolean;
      Error : out Status)
   is
      P, Q : Cursor;
   begin
      B := Empty;
      N := 0;
      while P.Used < Data'Length and N < Max loop
         pragma Loop_Invariant (P.Used <= Data'Length and P.Error = OK);
         pragma Loop_Invariant (Static => P = Prefix (Data, N));
         pragma
           Loop_Invariant
             (Static =>
                (for all I in 1 .. N =>
                   Prefix (Data, I).Used > Prefix (Data, I - 1).Used
                   and Element (B, I) = Prefix (Data, I).Glyph));
         pragma Loop_Variant (Increases => N);
         Q := Step (Data, P);
         exit when Q.Error /= OK;
         P := Q;
         N := N + 1;
         Set_Element (B, N, P.Glyph);
      end loop;
      Error := Stopped (Data, P, N);
      CRLF := P.Style = Windows;
   end Decode;
   procedure Join (Whole, Left, Right : String)
   with
     Ghost => Static,
     Pre   =>
       (Whole'Last <= Max_Bytes
        and Left'First = 1
        and Left'Length <= 4 * Max
        and Right'First = 1
        and Right'Length in 1 .. 4
        and Whole'Length = Left'Length + Right'Length)
       and then Whole (Whole'First .. Whole'First + Left'Length - 1) = Left
       and then Whole (Whole'First + Left'Length .. Whole'Last) = Right,
     Post  => Whole = Left & Right
   is
      Joined : constant String := Left & Right;
   begin
      for I in 1 .. Joined'Length loop
         if I <= Left'Length then
            pragma Assert (Whole (Whole'First + I - 1) = Left (I));
         else
            pragma
              Assert (Whole (Whole'First + I - 1) = Right (I - Left'Length));
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I => Whole (Whole'First + J - 1) = Joined (J));
      end loop;
   end Join;

   procedure Append
     (Raw    : in out Bytes;
      Size   : in out Natural;
      Header : Natural;
      Chunk  : String)
   with
     Pre  =>
       Header <= Size and Size <= Max_Bytes - 4 and Chunk'Length in 1 .. 4,
     Post =>
       (Static =>
          Size = Size'Old + Chunk'Length
          and then Raw (1 .. Size'Old) = Raw'Old (1 .. Size'Old)
          and then Raw (1 .. Header) = Raw'Old (1 .. Header)
          and then Raw (Header + 1 .. Size'Old)
                   = Raw'Old (Header + 1 .. Size'Old)
          and then Raw (Size'Old + 1 .. Size) = Chunk)
   is
   begin
      Raw (Size + 1 .. Size + Chunk'Length) := Chunk;
      Size := Size + Chunk'Length;
   end Append;

   procedure Encode
     (B    : Text;
      N    : Length;
      CRLF : Boolean;
      Raw  : in out Bytes;
      Size : in out Natural)
   is
      Header : constant Natural := Size;
   begin
      for I in 1 .. N loop
         Append (Raw, Size, Header, Unit (Element (B, I), CRLF));
         pragma
           Assert
             (Static =>
                Size - Unit (Element (B, I), CRLF)'Length
                = Header + Encoded (B, I - 1, CRLF)'Length);
         Join
           (Raw (Header + 1 .. Size),
            Encoded (B, I - 1, CRLF),
            Unit (Element (B, I), CRLF));
         pragma Loop_Invariant (Size in Header .. Header + 4 * I);
         pragma
           Loop_Invariant
             (Static => Size = Header + Encoded (B, I, CRLF)'Length);
         pragma
           Loop_Invariant
             (Static => Raw (1 .. Header) = Raw'Loop_Entry (1 .. Header));
         pragma
           Loop_Invariant
             (Static => Raw (Header + 1 .. Size) = Encoded (B, I, CRLF));
      end loop;
   end Encode;
end Codec;
