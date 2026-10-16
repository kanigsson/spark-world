--  Unit tests of the one-shot and streaming Brotli APIs.
--
--  The streams are built here, bit by bit, so that each one reaches one
--  rule of the format; agreement with the reference decoder on real streams
--  is run_diff.py's business, not this file's.

with Ada.Text_IO;

with Ore;
with Test_Checks; use Test_Checks;

with Brotli;          use Brotli;
with Brotli.Decoding; use Brotli.Decoding;

procedure Test_Brotli is

   use type Ore.Byte;
   use type Ore.Byte_Array;

   --  The workspace is about three megabytes: allocate it off the stack.
   type Workspace_Access is access Workspace;
   Work : constant Workspace_Access := new Workspace;

   ---------------------------------------------------------------------------
   --  A bit writer, least significant bit first as the format packs them.
   ---------------------------------------------------------------------------

   Max_Stream : constant := 256;

   type Stream is record
      Data : Byte_Array (1 .. Max_Stream) := [others => 0];
      Bits : Natural := 0;
   end record;

   procedure Put (S : in out Stream; Value : Natural; Width : Natural) is
   begin
      for K in 0 .. Width - 1 loop
         if (Value / 2**K) mod 2 = 1 then
            S.Data (1 + S.Bits / 8) :=
              S.Data (1 + S.Bits / 8) or Byte (2**(S.Bits mod 8));
         end if;
         S.Bits := S.Bits + 1;
      end loop;
   end Put;

   procedure Align (S : in out Stream) is
   begin
      S.Bits := (S.Bits + 7) / 8 * 8;
   end Align;

   function Bytes (S : Stream) return Byte_Array
   is (S.Data (1 .. (S.Bits + 7) / 8));

   --  WBITS = 16, the one-bit window code.
   procedure Window_16 (S : in out Stream) is
   begin
      Put (S, 0, 1);
   end Window_16;

   procedure Last_Empty (S : in out Stream) is
   begin
      Put (S, 1, 1);
      Put (S, 1, 1);
   end Last_Empty;

   --  The header of a meta-block of Length bytes in four nibbles.
   procedure Header (S : in out Stream; Length : Positive; Is_Last : Boolean)
   is
   begin
      Put (S, (if Is_Last then 1 else 0), 1);
      if Is_Last then
         Put (S, 0, 1);
      end if;
      Put (S, 0, 2);
      Put (S, Length - 1, 16);
   end Header;

   procedure Uncompressed (S : in out Stream; Text : String) is
   begin
      Header (S, Text'Length, Is_Last => False);
      Put (S, 1, 1);
      Align (S);
      for C of Text loop
         Put (S, Character'Pos (C), 8);
      end loop;
   end Uncompressed;

   --  A simple prefix code of one symbol, Width bits wide: read in zero
   --  bits wherever it is used.
   procedure One_Symbol (S : in out Stream; Symbol, Width : Natural) is
   begin
      Put (S, 1, 2);
      Put (S, 0, 2);
      Put (S, Symbol, Width);
   end One_Symbol;

   --  A compressed meta-block with one block type per category, no context
   --  modelling, and a one-symbol code for each of its three trees.
   procedure Compressed
     (S        : in out Stream;
      Length   : Positive;
      Literal  : Character;
      Command  : Natural;
      Distance : Natural) is
   begin
      Header (S, Length, Is_Last => True);
      Put (S, 0, 1);   --  NBLTYPESL = 1
      Put (S, 0, 1);   --  NBLTYPESI = 1
      Put (S, 0, 1);   --  NBLTYPESD = 1
      Put (S, 0, 2);   --  NPOSTFIX
      Put (S, 0, 4);   --  NDIRECT
      Put (S, 0, 2);   --  context mode LSB6
      Put (S, 0, 1);   --  NTREESL = 1
      Put (S, 0, 1);   --  NTREESD = 1
      One_Symbol (S, Character'Pos (Literal), 8);
      One_Symbol (S, Command, 10);
      One_Symbol (S, Distance, 6);
   end Compressed;

   ---------------------------------------------------------------------------
   --  Decoding
   ---------------------------------------------------------------------------

   type Result (Capacity : Natural) is record
      Output   : Byte_Array (1 .. Capacity);
      Consumed : Natural;
      Produced : Natural;
      Status   : Status_Type;
   end record;

   type Decoder_Access is access Decoder;
   Streaming : constant Decoder_Access := new Decoder;

   procedure Verify_Streaming (Input : Byte_Array; Expected : Result) is
      type Sizes is array (Positive range <>) of Positive;
      Input_Sizes                          : constant Sizes :=
        [1, 2, 3, 7, 31];
      Output_Sizes                         : constant Sizes := [1, 2, 7, 64];
      Buffer                               : Byte_Array (11 .. 74);
      Got                                  : Byte_Array (1 .. 4096);
      First, Available, Total, C, P, Calls : Natural;
      Status                               : Status_Type;
   begin
      if Expected.Status = Output_Too_Small then
         return;
      end if;
      for In_Size of Input_Sizes loop
         for Out_Size of Output_Sizes loop
            Reset (Streaming.all);
            First := 0;
            Available := 0;
            Total := 0;
            Calls := 0;
            Status := Need_Input;
            loop
               if Status = Need_Input then
                  Available := Natural'Min (Input'Length, Available + In_Size);
               end if;
               --  Non-one array bounds, empty input and an initial empty
               --  output exercise the cursor/suffix protocol as well.
               Process
                 (Streaming.all,
                  Input (Input'First + First .. Input'First + Available - 1),
                  Buffer (11 .. 10 + (if Calls = 0 then 0 else Out_Size)),
                  C,
                  P,
                  Status);
               First := First + C;
               if Total + P <= Got'Length then
                  Got (Total + 1 .. Total + P) := Buffer (11 .. 10 + P);
               end if;
               Total := Total + P;
               Calls := Calls + 1;
               exit when Status not in Need_Input | Need_Output;
               if Status = Need_Input and then Available = Input'Length then
                  Status := Truncated_Input;
                  exit;
               end if;
               exit when Calls > 100_000 or else Total > Got'Length;
            end loop;
            Check
              (Status = Expected.Status,
               "streaming status "
               & Status'Image
               & " expected "
               & Expected.Status'Image);
            if Status = OK then
               Check
                 (First = Expected.Consumed
                  and then Total = Expected.Produced
                  and then Got (1 .. Total) = Expected.Output (1 .. Total),
                  "streaming bytes and exact consumption");
               Process (Streaming.all, Input, Buffer, C, P, Status);
               Check
                 (Status = OK and then C = 0 and then P = 0,
                  "finished decoder is stable");
            elsif Status /= Truncated_Input then
               Process (Streaming.all, Input, Buffer, C, P, Status);
               Check
                 (Status = Expected.Status and then C = 0 and then P = 0,
                  "failed decoder is stable");
            end if;
         end loop;
      end loop;
   end Verify_Streaming;

   function Decode
     (Input : Byte_Array; Capacity : Natural := 1024) return Result is
   begin
      return R : Result (Capacity) do
         R.Output := [others => 0];
         Decompress
           (Input, R.Output, Work.all, R.Consumed, R.Produced, R.Status);
         Verify_Streaming (Input, R);
      end return;
   end Decode;

   function Text (R : Result) return String is
      T : String (1 .. R.Produced);
   begin
      for K in T'Range loop
         T (K) := Character'Val (R.Output (K));
      end loop;
      return T;
   end Text;

   procedure Expect_Status
     (Name : String; Input : Byte_Array; Status : Status_Type)
   is
      R : constant Result := Decode (Input);
   begin
      Check
        (R.Status = Status,
         Name & ": " & R.Status'Image & ", expected " & Status'Image);
   end Expect_Status;

   procedure Expect_Text (Name : String; Input : Byte_Array; Expected : String)
   is
      R : constant Result := Decode (Input);
   begin
      Check
        (R.Status = OK and then Text (R) = Expected,
         Name & ": " & R.Status'Image & " """ & Text (R) & """");
      Check (R.Consumed = Input'Length, Name & ": consumed whole stream");
   end Expect_Text;

   --  A stream from the reference encoder at quality 11: insert-and-copy,
   --  context modelling and a backward reference.
   Hello_Text : constant String :=
     "hello hello hello, brotli! hello hello hello, brotli!";
   Hello      : constant Byte_Array :=
     [16#1f#,
      16#34#,
      16#00#,
      16#f8#,
      16#05#,
      16#6a#,
      16#87#,
      16#d3#,
      16#fa#,
      16#ed#,
      16#ad#,
      16#53#,
      16#44#,
      16#71#,
      16#3c#,
      16#a9#,
      16#0f#,
      16#e1#,
      16#25#,
      16#18#,
      16#78#,
      16#74#,
      16#00#,
      16#03#,
      16#1c#,
      16#a0#,
      16#82#,
      16#9d#,
      16#06#,
      16#2b#,
      16#a7#,
      16#ea#,
      16#fc#,
      16#6c#,
      16#18#,
      16#18#];

begin
   Start ("brotli");

   --  Stream framing.
   Expect_Text ("empty stream", [16#06#], "");
   Expect_Status ("empty input", [1 .. 0 => 0], Truncated_Input);
   Expect_Status ("nonzero padding", [16#0E#], Invalid_Padding);

   declare
      S : Stream;
   begin
      --  The reserved window pattern 0010001, read from the right.
      Put (S, 1, 1);
      Put (S, 0, 3);
      Put (S, 1, 3);
      Last_Empty (S);
      Expect_Status ("reserved window bits", Bytes (S), Invalid_Window_Bits);
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Uncompressed (S, "hello");
      Uncompressed (S, ", world");
      Last_Empty (S);
      Expect_Text ("uncompressed meta-blocks", Bytes (S), "hello, world");

      declare
         R : constant Result := Decode (Bytes (S), Capacity => 11);
      begin
         Check (R.Status = Output_Too_Small, "output too small");
      end;
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Put (S, 0, 1);       --  ISLAST = 0
      Put (S, 0, 2);
      Put (S, 1, 16);      --  MLEN = 2
      Put (S, 1, 1);       --  ISUNCOMPRESSED
      Put (S, 1, 1);       --  a set bit in the padding
      Align (S);
      Put (S, 16#41#, 8);
      Put (S, 16#42#, 8);
      Last_Empty (S);
      Expect_Status ("uncompressed padding", Bytes (S), Invalid_Padding);
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Put (S, 0, 1);
      Put (S, 1, 2);       --  MNIBBLES = 5
      Put (S, 1, 16);
      Put (S, 0, 4);       --  ... whose last nibble is zero
      Put (S, 0, 1);
      Expect_Status ("exuberant nibble", Bytes (S), Invalid_Meta_Block_Length);
   end;

   --  Metadata.
   declare
      S : Stream;
   begin
      Window_16 (S);
      Put (S, 0, 1);
      Put (S, 3, 2);       --  MNIBBLES = 0: metadata
      Put (S, 0, 1);       --  reserved
      Put (S, 1, 2);       --  MSKIPBYTES = 1
      Put (S, 2, 8);       --  MSKIPLEN = 3
      Align (S);
      Put (S, 16#FFFFFF#, 24);
      Uncompressed (S, "after");
      Last_Empty (S);
      Expect_Text ("metadata skipped", Bytes (S), "after");
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Put (S, 0, 1);
      Put (S, 3, 2);
      Put (S, 1, 1);       --  reserved bit set
      Put (S, 0, 2);
      Last_Empty (S);
      Expect_Status ("metadata reserved bit", Bytes (S), Invalid_Reserved_Bit);
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Put (S, 0, 1);
      Put (S, 3, 2);
      Put (S, 0, 1);
      Put (S, 2, 2);       --  MSKIPBYTES = 2
      Put (S, 5, 8);
      Put (S, 0, 8);       --  ... whose last byte is zero
      Expect_Status
        ("metadata exuberant byte", Bytes (S), Invalid_Meta_Block_Length);
   end;

   --  Compressed meta-blocks made of one-symbol codes. Command 24 inserts
   --  three literals and copies two, and implies distance code 0; a
   --  meta-block of three bytes ends after the insert, so the copy is
   --  ignored.
   declare
      S : Stream;
   begin
      Window_16 (S);
      Compressed (S, 3, 'a', Command => 24, Distance => 0);
      Align (S);
      Expect_Text ("one-symbol codes, insert only", Bytes (S), "aaa");
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Compressed (S, 2, 'a', Command => 24, Distance => 0);
      Align (S);
      Expect_Status
        ("insert past the meta-block", Bytes (S), Invalid_Command_Length);
   end;

   --  Three literals, then a copy of two at the implicit last distance 4:
   --  past the three bytes written, so a dictionary reference with a copy
   --  length the dictionary does not have.
   declare
      S : Stream;
   begin
      Window_16 (S);
      Compressed (S, 5, 'a', Command => 24, Distance => 0);
      Align (S);
      Expect_Status
        ("dictionary word of length 2",
         Bytes (S),
         Invalid_Dictionary_Reference);
   end;

   --  Command 130 inserts nothing and copies four, with an explicit
   --  distance: code 0 is the last distance, 4, which is past the start of
   --  the output and so names word 3 of length four, untransformed.
   declare
      S : Stream;
   begin
      Window_16 (S);
      Compressed (S, 4, 'a', Command => 130, Distance => 0);
      Align (S);
      Expect_Text ("dictionary word", Bytes (S), "left");
   end;

   declare
      S : Stream;
   begin
      Window_16 (S);
      Header (S, 4, Is_Last => True);
      Put (S, 0, 9);
      Put (S, 0, 2);
      Put (S, 0, 2);
      Put (S, 1, 2);       --  simple code
      Put (S, 1, 2);       --  NSYM = 2
      Put (S, 97, 8);
      Put (S, 97, 8);      --  the same symbol twice
      Align (S);
      Expect_Status
        ("duplicate simple symbol", Bytes (S), Invalid_Simple_Code);
   end;

   --  A real stream, and every proper prefix of it.
   Expect_Text ("reference stream", Hello, Hello_Text);
   for N in 0 .. Hello'Length - 1 loop
      declare
         R : constant Result := Decode (Hello (1 .. N));
      begin
         Check (R.Status /= OK, "prefix of" & N'Image & " bytes rejected");
      end;
   end loop;

   --  Bounds that do not start at 1, and data after the stream.
   declare
      Input              : Byte_Array (101 .. 100 + Hello'Length + 3) :=
        [others => 16#AA#];
      Output             : Byte_Array (7 .. 6 + Hello_Text'Length);
      Consumed, Produced : Natural;
      Status             : Status_Type;
   begin
      Input (101 .. 100 + Hello'Length) := Hello;
      Decompress (Input, Output, Work.all, Consumed, Produced, Status);
      Check (Status = OK, "offset bounds: " & Status'Image);
      Check (Consumed = Hello'Length, "offset bounds: trailing data left");
      Check (Produced = Hello_Text'Length, "offset bounds: produced");
      Check
        (Character'Val (Output (7)) = 'h'
         and then Character'Val (Output (Output'Last)) = '!',
         "offset bounds: output");
   end;

   --  Completion must leave trailing bytes untouched even when a whole
   --  input buffer is offered at once, with offset bounds on both arrays.
   declare
      Input  : Byte_Array (101 .. 100 + Hello'Length + 3) :=
        [others => 16#AA#];
      Output : Byte_Array (7 .. 6 + Hello_Text'Length);
      C, P   : Natural;
      Status : Status_Type;
   begin
      Input (101 .. 100 + Hello'Length) := Hello;
      Reset (Streaming.all);
      Process (Streaming.all, Input, Output, C, P, Status);
      Check
        (Status = OK and then C = Hello'Length and then P = Output'Length,
         "streaming offset buffers and trailing suffix");
      Check
        (Character'Val (Output (7)) = 'h'
         and then Character'Val (Output (Output'Last)) = '!',
         "streaming offset output bytes");
   end;

   --  Zero-length metadata is a header, not an output stall.
   declare
      S : Stream;
   begin
      Window_16 (S);
      Put (S, 0, 1);
      Put (S, 3, 2);
      Put (S, 0, 3);
      Align (S);
      Last_Empty (S);
      Expect_Text ("empty metadata", Bytes (S), "");
   end;

   --  A workspace serves one decode after another.
   Expect_Text ("workspace reused", Hello, Hello_Text);

   Ada.Text_IO.New_Line;
   Report;
end Test_Brotli;
