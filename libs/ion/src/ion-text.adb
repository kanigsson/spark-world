with Ion.Buffers;
with Ion.Numbers;
with Ion.Scalars;
with Unicode_Text.UTF_8;

package body Ion.Text
  with SPARK_Mode
is
   use type Binary.Event_Kind;
   use type Word;
   Hex : constant String := "0123456789abcdef";
   LF  : constant String := [Character'Val (10)];

   procedure Quoted
     (Data      : String;
      Quote     : Character;
      Buffer    : in out String;
      Used      : in out Natural;
      Status    : in out Status_Type;
      Byte_Mode : Boolean := False)
   is
      P      : Natural := 0;
      V      : Natural;
      Width  : Positive;
      U      : Unicode_Text.UTF_8.Decoded_Unit;
      Escape : String (1 .. 10);
      Count  : Positive;
   begin
      if Status /= OK then
         return;
      end if;
      if not Byte_Mode and then not Unicode_Text.UTF_8.Is_Valid_UTF_8 (Data)
      then
         Status := Invalid_UTF8;
         return;
      end if;
      Buffers.Put (Buffer, Used, Quote, Status);
      while P < Data'Length loop
         pragma Loop_Invariant (P <= Data'Length and Used <= Buffer'Length);
         pragma Loop_Variant (Decreases => Data'Length - P);
         V := Byte (Data, P);
         Width := 1;
         if not Byte_Mode and V >= 128 then
            --  Classification gives Decode_One its local precondition.
            if Unicode_Text.UTF_8.Sequence_Width_At (Data, P) = 0 then
               Status := Invalid_UTF8;
               return;
            end if;
            U := Unicode_Text.UTF_8.Decode_One (Data, P);
            V := Natural (U.Value);
            Width := Positive (U.Width);
         end if;
         if V = Character'Pos (Quote) or V = 92 then
            Buffers.Put (Buffer, Used, Character'Val (92), Status);
            Buffers.Put (Buffer, Used, Character'Val (V), Status);
         elsif V in 32 .. 126 then
            Buffers.Put (Buffer, Used, Character'Val (V), Status);
         else
            Escape := [others => '0'];
            Escape (1) := Character'Val (92);
            if V <= 255 then
               Escape (2) := 'x';
               Count := 4;
            elsif V <= 65535 then
               Escape (2) := 'u';
               Count := 6;
            else
               Escape (2) := 'U';
               Count := 10;
            end if;
            for J in reverse 3 .. Count loop
               Escape (J) := Hex (1 + V mod 16);
               V := V / 16;
            end loop;
            Buffers.Append (Buffer, Used, Escape (1 .. Count), Status);
         end if;
         if Status /= OK then
            return;
         end if;
         P := P + Width;
      end loop;
      Buffers.Put (Buffer, Used, Quote, Status);
   end Quoted;

   procedure Natural_Text
     (N      : Natural;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type;
      Width  : Natural := 0)
   with
     Pre  => Used <= Buffer'Length and Width <= 16,
     Post => Used <= Buffer'Length
   is
      S : constant String := Natural'Image (N);
   begin
      if Width > S'Length - 1 then
         for J in 1 .. Width - (S'Length - 1) loop
            pragma Loop_Invariant (Used <= Buffer'Length);
            Buffers.Put (Buffer, Used, '0', Status);
         end loop;
      end if;
      Buffers.Append (Buffer, Used, S (S'First + 1 .. S'Last), Status);
   end Natural_Text;

   procedure Magnitude
     (Data         : String;
      Bits         : Positive;
      Signed_First : Boolean;
      Buffer       : in out String;
      Used         : in out Natural;
      Status       : in out Status_Type)
   with
     Pre  => Used <= Buffer'Length and Bits in 7 .. 8,
     Post => Used <= Buffer'Length
   is
      Temp : String (1 .. 32_768);
      N    : Natural;
   begin
      if Status /= OK then
         return;
      end if;
      Numbers.Image (Data, Bits, Signed_First, Temp, N, Status);
      Buffers.Append (Buffer, Used, Temp (1 .. N), Status);
   end Magnitude;

   procedure Float_Text
     (Data   : String;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with
     Pre  => Used <= Buffer'Length and Data'Length in 0 | 4 | 8,
     Post => Used <= Buffer'Length
   is
      W                : Word := 0;
      Mantissa         : Word;
      Exponent, Power  : Integer;
      Negative         : Boolean;
      Raw              : String (1 .. 8);
      Temp             : String (1 .. 1100);
      N                : Natural;
      C                : Character;
      E                : Natural;
      Bits             : Positive;
      First            : Positive := 1;
      Decimal_Exponent : Integer;
   begin
      for C of Data loop
         W := W * 256 + Word (Character'Pos (C));
      end loop;
      if Data'Length = 4 then
         Negative := W / 2**31 = 1;
         E := Natural ((W / 2**23) mod 256);
         Mantissa := W mod 2**23;
         Bits := 23;
         Exponent := Integer (E) - 127 - 23;
      else
         Negative := W / 2**63 = 1;
         E := Natural ((W / 2**52) mod 2048);
         Mantissa := W mod 2**52;
         Bits := 52;
         Exponent := Integer (E) - 1023 - 52;
      end if;
      if E = (if Bits = 23 then 255 else 2047) then
         Buffers.Append
           (Buffer,
            Used,
            (if Mantissa /= 0
             then "nan"
             elsif Negative
             then "-inf"
             else "+inf"),
            Status);
         return;
      end if;
      if E = 0 then
         Exponent := Exponent + 1;
      else
         Mantissa := Mantissa + 2**Bits;
      end if;
      if Negative then
         Buffers.Put (Buffer, Used, '-', Status);
      end if;
      if Mantissa = 0 then
         Buffers.Append (Buffer, Used, "0e0", Status);
         return;
      end if;
      for J in reverse Raw'Range loop
         Raw (J) := Character'Val (Mantissa mod 256);
         Mantissa := Mantissa / 256;
      end loop;
      Numbers.Image (Raw, 8, False, Temp, N, Status);
      if Status /= OK then
         return;
      end if;
      --  Multiply uses little-endian decimal digits, not character images.
      for J in 1 .. N / 2 loop
         C := Temp (J);
         Temp (J) := Temp (N + 1 - J);
         Temp (N + 1 - J) := C;
      end loop;
      for J in 1 .. N loop
         Temp (J) := Character'Val (Character'Pos (Temp (J)) mod 16);
      end loop;
      Power := abs Exponent;
      while Power > 0 loop
         pragma Loop_Invariant (N <= Temp'Length and Used <= Buffer'Length);
         pragma Loop_Variant (Decreases => Power);
         Numbers.Multiply
           (Temp, N, (if Exponent < 0 then 5 else 2), 0, Status);
         if Status /= OK then
            return;
         end if;
         Power := Power - 1;
      end loop;
      Decimal_Exponent := Integer'Min (Exponent, 0);
      while First < N and then Temp (First) = Character'Val (0) loop
         pragma Loop_Invariant (First <= N and N <= Temp'Length);
         pragma
           Loop_Invariant
             (Decimal_Exponent = Integer'Min (Exponent, 0) + (First - 1));
         pragma Loop_Variant (Decreases => N - First);
         First := First + 1;
         Decimal_Exponent := Decimal_Exponent + 1;
      end loop;
      for J in reverse First .. N loop
         pragma Loop_Invariant (Used <= Buffer'Length);
         Buffers.Put
           (Buffer,
            Used,
            Character'Val (48 + Character'Pos (Temp (J)) mod 10),
            Status);
      end loop;
      Buffers.Put (Buffer, Used, 'e', Status);
      if Decimal_Exponent < 0 then
         Buffers.Put (Buffer, Used, '-', Status);
         Natural_Text (Natural (-Decimal_Exponent), Buffer, Used, Status);
      else
         Natural_Text (Natural (Decimal_Exponent), Buffer, Used, Status);
      end if;
   end Float_Text;

   procedure Timestamp_Text
     (Data   : String;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with Pre => Used <= Buffer'Length, Post => Used <= Buffer'Length
   is
      T       : Scalars.Timestamp;
      Minutes : Integer;
      Temp    : String (1 .. 32_768);
      N       : Natural;
   begin
      if Status /= OK then
         return;
      end if;
      Scalars.Read_Timestamp (Data, T, Status);
      if Status /= OK then
         return;
      end if;
      Minutes := Integer (T.Hour) * 60 + Integer (T.Minute) + T.Offset;
      if T.Precision >= 3 then
         if Minutes < 0 then
            Minutes := Minutes + 1440;
            if T.Day > 1 then
               T.Day := T.Day - 1;
            else
               if T.Month > 1 then
                  T.Month := T.Month - 1;
               elsif T.Year > 1 then
                  T.Year := T.Year - 1;
                  T.Month := 12;
               else
                  Status := Resource_Limit;
                  return;
               end if;
               T.Day := Scalars.Days (T.Year, T.Month);
            end if;
         elsif Minutes >= 1440 then
            Minutes := Minutes - 1440;
            if T.Day < Scalars.Days (T.Year, T.Month) then
               T.Day := T.Day + 1;
            else
               T.Day := 1;
               if T.Month < 12 then
                  T.Month := T.Month + 1;
               elsif T.Year < 9999 then
                  T.Year := T.Year + 1;
                  T.Month := 1;
               else
                  Status := Resource_Limit;
                  return;
               end if;
            end if;
         end if;
         T.Hour := Minutes / 60;
         T.Minute := Minutes mod 60;
      end if;
      Natural_Text (T.Year, Buffer, Used, Status, 4);
      if T.Precision = 0 then
         Buffers.Put (Buffer, Used, 'T', Status);
         return;
      end if;
      Buffers.Put (Buffer, Used, '-', Status);
      Natural_Text (T.Month, Buffer, Used, Status, 2);
      if T.Precision = 1 then
         Buffers.Put (Buffer, Used, 'T', Status);
         return;
      end if;
      Buffers.Put (Buffer, Used, '-', Status);
      Natural_Text (T.Day, Buffer, Used, Status, 2);
      if T.Precision = 2 then
         return;
      end if;
      Buffers.Put (Buffer, Used, 'T', Status);
      Natural_Text (T.Hour, Buffer, Used, Status, 2);
      Buffers.Put (Buffer, Used, ':', Status);
      Natural_Text (T.Minute, Buffer, Used, Status, 2);
      if T.Precision >= 4 then
         Buffers.Put (Buffer, Used, ':', Status);
         Natural_Text (T.Second, Buffer, Used, Status, 2);
      end if;
      if T.Precision = 5 then
         Numbers.Image
           (Slice (Data, T.Fraction_Pos, Data'Length - T.Fraction_Pos),
            8,
            True,
            Temp,
            N,
            Status);
         if Status /= OK then
            return;
         end if;
         if T.Fraction_Scale < N then
            Status := Invalid_Data;
            return;
         end if;
         if T.Fraction_Scale >= Buffer'Length - Used then
            Status := Resource_Limit;
            return;
         end if;
         Buffers.Put (Buffer, Used, '.', Status);
         for J in 1 .. T.Fraction_Scale - N loop
            pragma Loop_Invariant (Used <= Buffer'Length);
            Buffers.Put (Buffer, Used, '0', Status);
         end loop;
         Buffers.Append (Buffer, Used, Temp (1 .. N), Status);
      end if;
      if T.Unknown_Offset then
         Buffers.Append (Buffer, Used, "-00:00", Status);
      elsif T.Offset = 0 then
         Buffers.Put (Buffer, Used, 'Z', Status);
      else
         Buffers.Put
           (Buffer, Used, (if T.Offset < 0 then '-' else '+'), Status);
         Natural_Text (abs T.Offset / 60, Buffer, Used, Status, 2);
         Buffers.Put (Buffer, Used, ':', Status);
         Natural_Text (abs T.Offset mod 60, Buffer, Used, Status, 2);
      end if;
   end Timestamp_Text;

   procedure Symbol_Text
     (T      : Symbols.Table;
      SID    : Symbol_ID;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with
     Pre  => Symbols.Valid (T) and Used <= Buffer'Length,
     Post => Used <= Buffer'Length
   is
   begin
      if not Symbols.Exists (T, SID) then
         Status := Invalid_Data;
      elsif not Symbols.Known (T, SID) then
         Buffers.Append (Buffer, Used, "$0", Status);
      else
         Quoted (Symbols.Text (T, SID), ''', Buffer, Used, Status);
      end if;
   end Symbol_Text;

   procedure Scalar_Text
     (Data   : String;
      Item   : Binary.Event;
      T      : Symbols.Table;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with
     Pre  => Used <= Buffer'Length and Symbols.Valid (T),
     Post => Used <= Buffer'Length
   is
      P       : Natural := 0;
      SID     : Natural;
      Base64  : constant String :=
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
      B, C, D : Natural;
      function Name (K : Kind) return String
      is (case K is
            when Null_Kind      => "null",
            when Bool_Kind      => "bool",
            when Int_Kind       => "int",
            when Float_Kind     => "float",
            when Decimal_Kind   => "decimal",
            when Timestamp_Kind => "timestamp",
            when Symbol_Kind    => "symbol",
            when String_Kind    => "string",
            when Clob_Kind      => "clob",
            when Blob_Kind      => "blob",
            when List_Kind      => "list",
            when Sexp_Kind      => "sexp",
            when Struct_Kind    => "struct");
   begin
      if Status /= OK then
         return;
      end if;
      if Item.Is_Null then
         Buffers.Append
           (Buffer, Used, "null." & Name (Item.Value_Kind), Status);
         return;
      end if;
      case Item.Value_Kind is
         when Null_Kind      =>
            Buffers.Append (Buffer, Used, "null", Status);

         when Bool_Kind      =>
            Buffers.Append
              (Buffer, Used, (if Item.Bool then "true" else "false"), Status);

         when Int_Kind       =>
            if Item.Negative then
               Buffers.Put (Buffer, Used, '-', Status);
            end if;
            Magnitude (Data, 8, False, Buffer, Used, Status);

         when Decimal_Kind   =>
            if Data'Length = 0 then
               Buffers.Append (Buffer, Used, "0d0", Status);
               return;
            end if;
            Scalars.Skip_Var (Data, P, Status);
            if Status /= OK then
               return;
            end if;
            if P < Data'Length and then Byte (Data, P) >= 128 then
               Buffers.Put (Buffer, Used, '-', Status);
            end if;
            Magnitude
              (Slice (Data, P, Data'Length - P),
               8,
               True,
               Buffer,
               Used,
               Status);
            Buffers.Put (Buffer, Used, 'd', Status);
            if (Byte (Data, 0) / 64) mod 2 = 1 then
               Buffers.Put (Buffer, Used, '-', Status);
            end if;
            Magnitude (Slice (Data, 0, P), 7, True, Buffer, Used, Status);

         when Timestamp_Kind =>
            Timestamp_Text (Data, Buffer, Used, Status);

         when Float_Kind     =>
            if Data'Length not in 0 | 4 | 8 then
               Status := Invalid_Data;
            else
               Float_Text (Data, Buffer, Used, Status);
            end if;

         when String_Kind    =>
            Quoted (Data, '"', Buffer, Used, Status);

         when Symbol_Kind    =>
            Numbers.UInt (Data, SID, Status);
            if Status = OK then
               Symbol_Text (T, SID, Buffer, Used, Status);
            end if;

         when Clob_Kind      =>
            Buffers.Append (Buffer, Used, "{{", Status);
            Quoted (Data, '"', Buffer, Used, Status, Byte_Mode => True);
            Buffers.Append (Buffer, Used, "}}", Status);

         when Blob_Kind      =>
            Buffers.Append (Buffer, Used, "{{", Status);
            while P < Data'Length loop
               pragma
                 Loop_Invariant (P <= Data'Length and Used <= Buffer'Length);
               pragma Loop_Variant (Decreases => Data'Length - P);
               B := Byte (Data, P);
               C := (if Data'Length - P >= 2 then Byte (Data, P + 1) else 0);
               D := (if Data'Length - P >= 3 then Byte (Data, P + 2) else 0);
               Buffers.Put (Buffer, Used, Base64 (1 + B / 4), Status);
               Buffers.Put
                 (Buffer, Used, Base64 (1 + (B mod 4) * 16 + C / 16), Status);
               Buffers.Put
                 (Buffer,
                  Used,
                  (if Data'Length - P >= 2
                   then Base64 (1 + (C mod 16) * 4 + D / 64)
                   else '='),
                  Status);
               Buffers.Put
                 (Buffer,
                  Used,
                  (if Data'Length - P >= 3
                   then Base64 (1 + D mod 64)
                   else '='),
                  Status);
               P := P + Natural'Min (3, Data'Length - P);
            end loop;
            Buffers.Append (Buffer, Used, "}}", Status);

         when others         =>
            Status := Invalid_Data;
      end case;
   end Scalar_Text;

   procedure Write_Event
     (Data         : String;
      Item         : Binary.Event;
      Symbol_Table : Symbols.Table;
      P            : in out State;
      Buffer       : in out String;
      Used         : in out Natural;
      Status       : in out Status_Type)
   is
      procedure Indent
      with Pre => Used <= Buffer'Length, Post => Used <= Buffer'Length
      is
      begin
         for J in 1 .. P.Depth * 2 loop
            pragma Loop_Invariant (Used <= Buffer'Length);
            Buffers.Put (Buffer, Used, ' ', Status);
         end loop;
      end Indent;
   begin
      if Status /= OK then
         return;
      end if;
      if Item.Event_Type = Binary.Version then
         return;
      end if;
      if Item.Event_Type = Binary.Container_End then
         if P.Depth = 0 then
            Status := Invalid_Data;
            return;
         end if;
         if P.Stack (P.Depth).Has_Value then
            Buffers.Append (Buffer, Used, LF, Status);
         end if;
         P.Depth := P.Depth - 1;
         Indent;
         Buffers.Put
           (Buffer,
            Used,
            (case Item.Value_Kind is
               when List_Kind => ']',
               when Sexp_Kind => ')',
               when others    => '}'),
            Status);
      else
         if P.Depth > 0 then
            if P.Stack (P.Depth).Has_Value then
               if P.Stack (P.Depth).Value_Kind /= Sexp_Kind then
                  Buffers.Put (Buffer, Used, ',', Status);
               end if;
            end if;
            Buffers.Append (Buffer, Used, LF, Status);
            Indent;
            P.Stack (P.Depth).Has_Value := True;
         end if;
         if Item.Has_Field then
            Symbol_Text (Symbol_Table, Item.Field, Buffer, Used, Status);
            Buffers.Append (Buffer, Used, ": ", Status);
         end if;
         for J in 1 .. Item.Annotation_Count loop
            pragma Loop_Invariant (Used <= Buffer'Length);
            Symbol_Text
              (Symbol_Table, Item.Annotations (J), Buffer, Used, Status);
            Buffers.Append (Buffer, Used, "::", Status);
         end loop;
         if Item.Event_Type = Binary.Container_Start then
            if P.Depth = Max_Depth or Item.Value_Kind not in Container_Kind
            then
               Status := Resource_Limit;
               return;
            end if;
            Buffers.Put
              (Buffer,
               Used,
               (case Item.Value_Kind is
                  when List_Kind => '[',
                  when Sexp_Kind => '(',
                  when others    => '{'),
               Status);
            P.Depth := P.Depth + 1;
            P.Stack (P.Depth) :=
              (Value_Kind => Item.Value_Kind, Has_Value => False);
         else
            Scalar_Text
              (Slice (Data, Item.First, Item.Length),
               Item,
               Symbol_Table,
               Buffer,
               Used,
               Status);
         end if;
      end if;
      if P.Depth = 0 then
         Buffers.Append (Buffer, Used, LF, Status);
      end if;
   end Write_Event;
end Ion.Text;
