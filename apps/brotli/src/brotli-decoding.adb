with Brotli.Bit_Readers;  use Brotli.Bit_Readers;
with Brotli.Prefix_Codes; use Brotli.Prefix_Codes;
with Brotli.RFC_Tables;   use Brotli.RFC_Tables;
with Ore;

package body Brotli.Decoding
  with SPARK_Mode => On
is

   use type Ore.Byte;

   ---------------------------------------------------------------------------
   --  Constant tables (sections 5 and 6)
   ---------------------------------------------------------------------------

   subtype Length_Code is Natural range 0 .. 23;

   Insert_Base : constant array (Length_Code) of Natural :=
     [0,
      1,
      2,
      3,
      4,
      5,
      6,
      8,
      10,
      14,
      18,
      26,
      34,
      50,
      66,
      98,
      130,
      194,
      322,
      578,
      1090,
      2114,
      6210,
      22594];

   Insert_Extra : constant array (Length_Code) of Field_Width :=
     [0,
      0,
      0,
      0,
      0,
      0,
      1,
      1,
      2,
      2,
      3,
      3,
      4,
      4,
      5,
      5,
      6,
      7,
      8,
      9,
      10,
      12,
      14,
      24];

   Copy_Base : constant array (Length_Code) of Natural :=
     [2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      12,
      14,
      18,
      22,
      30,
      38,
      54,
      70,
      102,
      134,
      198,
      326,
      582,
      1094,
      2118];

   Copy_Extra : constant array (Length_Code) of Field_Width :=
     [0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      1,
      1,
      2,
      2,
      3,
      3,
      4,
      4,
      5,
      5,
      6,
      7,
      8,
      9,
      10,
      24];

   --  An insert-and-copy symbol is a cell of 64 symbols, selecting the
   --  upper bits of the insert and copy length codes, and six bits that
   --  give their lower three bits each. The first two cells imply distance
   --  code 0; the other nine are these.
   subtype Cell is Natural range 0 .. 8;

   Insert_High : constant array (Cell) of Natural range 0 .. 2 :=
     [0, 0, 1, 1, 0, 2, 1, 2, 2];

   Copy_High : constant array (Cell) of Natural range 0 .. 2 :=
     [0, 1, 0, 1, 2, 0, 2, 1, 2];

   Num_Block_Count_Codes : constant := 26;

   subtype Block_Count_Code is Natural range 0 .. Num_Block_Count_Codes - 1;

   Block_Count_Base : constant array (Block_Count_Code) of Positive :=
     [1,
      5,
      9,
      13,
      17,
      25,
      33,
      41,
      49,
      65,
      81,
      97,
      113,
      145,
      177,
      209,
      241,
      305,
      369,
      497,
      753,
      1265,
      2289,
      4337,
      8433,
      16625];

   Block_Count_Extra : constant array (Block_Count_Code) of Field_Width :=
     [2,
      2,
      2,
      2,
      3,
      3,
      3,
      3,
      4,
      4,
      4,
      4,
      5,
      5,
      5,
      5,
      6,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      24];

   --  The sixteen short distance codes (section 4): which of the last four
   --  distances, counted back from the last, and what to add to it.
   Short_Ring_Back : constant array (0 .. 15) of Natural range 0 .. 3 :=
     [0, 1, 2, 3, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1];

   Short_Offset : constant array (0 .. 15) of Integer range -3 .. 3 :=
     [0, 0, 0, 0, -1, 1, -2, 2, -3, 3, -1, 1, -2, 2, -3, 3];

   --  An overlapping copy up to this long is made a byte at a time; a longer
   --  one in block moves, whose fixed cost only pays off on a long run. The
   --  threshold was measured.
   Short_Copy : constant := 64;

   ---------------------------------------------------------------------------
   --  Decoder state
   ---------------------------------------------------------------------------

   --  The longest distance a code can name: offset and extra bits at their
   --  largest, NPOSTFIX = 3 and NDIRECT = 120.
   Max_Distance : constant := (4 * 2**24 - 5) * 8 + 7 + 120 + 1;

   --  The distance alphabet for a meta-block's NPOSTFIX and NDIRECT.
   function Distance_Alphabet
     (NPostfix : Postfix_Bits; NDirect : Direct_Codes) return Alphabet_Size
   is (16 + NDirect + 48 * Pow2 (NPostfix));

   function Block_OK (B : Block_State) return Boolean
   is (B.Last < B.N
       and then (if B.N >= 2 then B.Second < B.N)
       and then Valid (B.Type_Tree, B.N + 2)
       and then Valid (B.Count_Tree, Num_Block_Count_Codes))
   with Ghost;

   function Blocks_OK (B : Block_States) return Boolean
   is (for all C in Category => Block_OK (B (C)))
   with Ghost;

   function Groups_OK
     (Work : Workspace; Distance_Limit : Alphabet_Size) return Boolean
   is ((for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (Work.Command_Trees (K), Max_Alphabet))
       and then (for all K in Tree_Index =>
                   Valid (Work.Distance_Trees (K), Distance_Limit)))
   with Ghost;

   --  The byte Back positions before the next one to be written, or zero
   --  before the start of the stream (section 7.1).
   function Byte_Before
     (Output : Byte_Array; Pos : Natural; Back : Positive) return Byte
   is (if Pos >= Back then Output (Output'First + (Pos - Back)) else 0)
   with Pre => Pos <= Output'Length;

   subtype Context_Id is Natural range 0 .. 63;

   function Literal_Context
     (Mode : Context_Mode; P1, P2 : Byte) return Context_Id
   is (case Mode is
         when 0 => Natural (P1 and 16#3F#),
         when 1 => Natural (P1 / 4),
         when 2 => Natural (Byte (Lut0 (P1)) or Byte (Lut1 (P2))) mod 64,
         when 3 => Lut2 (P1) * 8 + Lut2 (P2));

   ---------------------------------------------------------------------------
   --  Small fields
   ---------------------------------------------------------------------------

   --  The variable-length code of NBLTYPES and NTREES, minus one (section
   --  9.2): a value of 0 .. 255 in 1 .. 11 bits.
   procedure Read_Var_Len_Uint8
     (Input    : Byte_Array;
      Position : in out Natural;
      Value    : out Natural;
      Status   : out Status_Type)
   with Global => null, Post => Value <= 255 and then Position >= Position'Old;

   procedure Read_Var_Len_Uint8
     (Input    : Byte_Array;
      Position : in out Natural;
      Value    : out Natural;
      Status   : out Status_Type)
   is
      Bit, N, Extra : Natural;
   begin
      Value := 0;
      Read (Input, Position, 1, Bit, Status);
      if Status /= OK or else Bit = 0 then
         return;
      end if;
      Read (Input, Position, 3, N, Status);
      if Status /= OK then
         return;
      end if;
      if N = 0 then
         Value := 1;
         return;
      end if;
      Read (Input, Position, N, Extra, Status);
      if Status /= OK then
         return;
      end if;
      Value := Pow2 (N) + Extra;
   end Read_Var_Len_Uint8;

   --  A block count: a symbol of the block count code, then its extra bits.
   procedure Read_Block_Count
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Value    : out Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Valid (T, Num_Block_Count_Codes),
     Post   => Value in 1 .. Max_Block_Count and then Position >= Position'Old;

   procedure Read_Block_Count
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Value    : out Natural;
      Status   : out Status_Type)
   is
      Code  : Symbol;
      Extra : Natural;
   begin
      Value := 1;
      Read_Symbol (Input, Position, T, Num_Block_Count_Codes, Code, Status);
      if Status /= OK then
         return;
      end if;
      Read (Input, Position, Block_Count_Extra (Code), Extra, Status);
      if Status /= OK then
         return;
      end if;
      Value := Block_Count_Base (Code) + Extra;
   end Read_Block_Count;

   ---------------------------------------------------------------------------
   --  Block switching (section 6)
   ---------------------------------------------------------------------------

   --  The block-switch header of one category: NBLTYPES and, when there
   --  is more than one type, the two codes and the first block count.
   procedure Read_Block_Partition
     (Input    : Byte_Array;
      Position : in out Natural;
      B        : out Block_State;
      Status   : out Status_Type)
   with Global => null, Post => Block_OK (B) and then Position >= Position'Old;

   procedure Read_Block_Partition
     (Input    : Byte_Array;
      Position : in out Natural;
      B        : out Block_State;
      Status   : out Status_Type)
   is
      N : Natural;
   begin
      B := (others => <>);
      Read_Var_Len_Uint8 (Input, Position, N, Status);
      if Status /= OK or else N = 0 then
         return;
      end if;
      B.N := N + 1;
      Read_Code (Input, Position, B.N + 2, B.Type_Tree, Status);
      if Status /= OK then
         return;
      end if;
      Read_Code (Input, Position, Num_Block_Count_Codes, B.Count_Tree, Status);
      if Status /= OK then
         return;
      end if;
      Read_Block_Count (Input, Position, B.Count_Tree, B.Count, Status);
   end Read_Block_Partition;

   --  Start the next block of a category: its type, then its count.
   procedure Switch_Block
     (Input    : Byte_Array;
      Position : in out Natural;
      B        : in out Block_State;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Block_OK (B) and then B.N >= 2,
     Post   =>
       Block_OK (B)
       and then B.N = B.N'Old
       and then Position >= Position'Old
       and then (if Status = OK then B.Count >= 1);

   procedure Switch_Block
     (Input    : Byte_Array;
      Position : in out Natural;
      B        : in out Block_State;
      Status   : out Status_Type)
   is
      Code     : Symbol;
      New_Type : Natural;
      Count    : Natural;
   begin
      Read_Symbol (Input, Position, B.Type_Tree, B.N + 2, Code, Status);
      if Status /= OK then
         return;
      end if;
      Read_Block_Count (Input, Position, B.Count_Tree, Count, Status);
      if Status /= OK then
         return;
      end if;

      New_Type :=
        (case Code is
           when 0      => B.Second,
           when 1      => B.Last + 1,
           when others => Code - 2);
      if New_Type >= B.N then
         New_Type := New_Type - B.N;
      end if;
      B.Second := B.Last;
      B.Last := New_Type;
      B.Count := Count;
   end Switch_Block;

   --  Account for one symbol of a category, switching block first when the
   --  current one is used up. A category with one type never switches.
   procedure Next_Symbol_Of
     (Input    : Byte_Array;
      Position : in out Natural;
      B        : in out Block_State;
      Status   : out Status_Type)
   with
     Global => null,
     Inline,
     Pre    => Block_OK (B),
     Post   =>
       Block_OK (B) and then B.N = B.N'Old and then Position >= Position'Old;

   procedure Next_Symbol_Of
     (Input    : Byte_Array;
      Position : in out Natural;
      B        : in out Block_State;
      Status   : out Status_Type) is
   begin
      Status := OK;
      if B.N = 1 then
         return;
      end if;
      if B.Count = 0 then
         Switch_Block (Input, Position, B, Status);
         if Status /= OK then
            return;
         end if;
      end if;
      B.Count := B.Count - 1;
   end Next_Symbol_Of;

   ---------------------------------------------------------------------------
   --  Context maps (section 7.3)
   ---------------------------------------------------------------------------

   procedure Inverse_Move_To_Front (Map : in out Context_Map; Size : Natural)
   with Global => null, Pre => Map'First = 0 and then Size - 1 <= Map'Last;

   procedure Inverse_Move_To_Front (Map : in out Context_Map; Size : Natural)
   is
      MTF   : array (Tree_Index) of Tree_Index;
      Index : Tree_Index;
      Value : Tree_Index;
   begin
      for K in Tree_Index loop
         MTF (K) := K;
      end loop;
      for I in 0 .. Size - 1 loop
         Index := Map (I);
         Value := MTF (Index);
         Map (I) := Value;
         for K in reverse 1 .. Index loop
            MTF (K) := MTF (K - 1);
         end loop;
         MTF (0) := Value;
      end loop;
   end Inverse_Move_To_Front;

   --  Read a context map of Size entries into Map (0 .. Size - 1), and the
   --  number of trees it refers to.
   procedure Read_Context_Map
     (Input     : Byte_Array;
      Position  : in out Natural;
      Map       : in out Context_Map;
      Size      : Positive;
      Num_Trees : out Type_Count;
      Status    : out Status_Type)
   with
     Global => null,
     Pre    => Map'First = 0 and then Size - 1 <= Map'Last,
     Post   => Position >= Position'Old;

   procedure Read_Context_Map
     (Input     : Byte_Array;
      Position  : in out Natural;
      Map       : in out Context_Map;
      Size      : Positive;
      Num_Trees : out Type_Count;
      Status    : out Status_Type)
   is
      N       : Natural;
      Use_RLE : Natural;
      RLE_Max : Natural range 0 .. 16 := 0;
      T       : Tree;
      I       : Natural := 0;
      Code    : Symbol;
      Extra   : Natural;
      Run     : Positive;
      IMTF    : Natural;
   begin
      Num_Trees := 1;
      Read_Var_Len_Uint8 (Input, Position, N, Status);
      if Status /= OK then
         return;
      end if;
      Num_Trees := N + 1;
      if Num_Trees = 1 then
         Map (0 .. Size - 1) := [others => 0];
         return;
      end if;

      Read (Input, Position, 1, Use_RLE, Status);
      if Status /= OK then
         return;
      end if;
      if Use_RLE = 1 then
         Read (Input, Position, 4, Extra, Status);
         if Status /= OK then
            return;
         end if;
         RLE_Max := Extra + 1;
      end if;

      Read_Code (Input, Position, Num_Trees + RLE_Max, T, Status);
      if Status /= OK then
         return;
      end if;

      while I < Size loop
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         pragma Loop_Variant (Increases => I);
         Read_Symbol (Input, Position, T, Num_Trees + RLE_Max, Code, Status);
         if Status /= OK then
            return;
         end if;
         if Code = 0 then
            Map (I) := 0;
            I := I + 1;
         elsif Code <= RLE_Max then
            Read (Input, Position, Code, Extra, Status);
            if Status /= OK then
               return;
            end if;
            Run := Pow2 (Code) + Extra;
            if Run > Size - I then
               Status := Invalid_Context_Map;
               return;
            end if;
            Map (I .. I + Run - 1) := [others => 0];
            I := I + Run;
         else
            Map (I) := Code - RLE_Max;
            I := I + 1;
         end if;
      end loop;

      Read (Input, Position, 1, IMTF, Status);
      if Status /= OK then
         return;
      end if;
      if IMTF = 1 then
         Inverse_Move_To_Front (Map, Size);
      end if;
   end Read_Context_Map;

   --  Read the first Count trees of Group over an alphabet of Limit.
   procedure Read_Tree_Group
     (Input    : Byte_Array;
      Position : in out Natural;
      Group    : in out Tree_Group;
      Count    : Type_Count;
      Limit    : Alphabet_Size;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => (for all K in Tree_Index => Valid (Group (K), Limit)),
     Post   =>
       (for all K in Tree_Index => Valid (Group (K), Limit))
       and then Position >= Position'Old;

   procedure Read_Tree_Group
     (Input    : Byte_Array;
      Position : in out Natural;
      Group    : in out Tree_Group;
      Count    : Type_Count;
      Limit    : Alphabet_Size;
      Status   : out Status_Type) is
   begin
      Status := OK;
      for K in 0 .. Count - 1 loop
         pragma
           Loop_Invariant
             (for all J in Tree_Index => Valid (Group (J), Limit));
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         Read_Code (Input, Position, Limit, Group (K), Status);
         if Status /= OK then
            return;
         end if;
      end loop;
   end Read_Tree_Group;

   ---------------------------------------------------------------------------
   --  Distances (section 4)
   ---------------------------------------------------------------------------

   procedure Decode_Distance
     (Input     : Byte_Array;
      Position  : in out Natural;
      Code      : Symbol;
      NPostfix  : Postfix_Bits;
      NDirect   : Direct_Codes;
      Ring      : Distance_Ring;
      Ring_Last : Ring_Slot;
      Value     : out Positive;
      Status    : out Status_Type)
   with
     Global => null,
     Pre    => Code < Distance_Alphabet (NPostfix, NDirect),
     Post   => Value <= Max_Distance and then Position >= Position'Old;

   procedure Decode_Distance
     (Input     : Byte_Array;
      Position  : in out Natural;
      Code      : Symbol;
      NPostfix  : Postfix_Bits;
      NDirect   : Direct_Codes;
      Ring      : Distance_Ring;
      Ring_Last : Ring_Slot;
      Value     : out Positive;
      Status    : out Status_Type)
   is
      Postfix : constant Positive := Pow2 (NPostfix);
      X       : Natural;
      N_Bits  : Field_Width;
      Offset  : Natural;
      Extra   : Natural;
      V       : Integer;
   begin
      Value := 1;
      Status := OK;
      if Code < 16 then
         V :=
           Ring ((Ring_Last - Short_Ring_Back (Code)) mod 4)
           + Short_Offset (Code);
         if V <= 0 then
            Status := Invalid_Distance;
            return;
         end if;
         Value := V;

      elsif Code < 16 + NDirect then
         Value := Code - 15;

      else
         X := Code - NDirect - 16;
         pragma Assert (X < 24 * (2 * Postfix));
         pragma Assert (X / (2 * Postfix) <= 23);
         N_Bits := 1 + X / (2 * Postfix);
         Offset := (2 + (X / Postfix) mod 2) * Pow2 (N_Bits) - 4;
         Read (Input, Position, N_Bits, Extra, Status);
         if Status /= OK then
            return;
         end if;
         pragma Assert (Offset + Extra < 4 * 2**24);
         Value := (Offset + Extra) * Postfix + X mod Postfix + NDirect + 1;
      end if;
   end Decode_Distance;

   --  Write Length bytes at Pos, copied from Dist bytes back: a block move
   --  where source and destination do not overlap, otherwise a repeat of the
   --  last Dist bytes. Only short overlapping copies go a byte at a time; the
   --  byte loop is slow because each load waits on the store before it. A
   --  long overlapping copy moves everything from where the source began to
   --  where the output has reached, which never overlaps its destination and
   --  doubles each time.
   procedure Copy_Back
     (Output : in out Byte_Array;
      Pos    : in out Natural;
      Dist   : Positive;
      Length : Natural)
   with
     Global                 => null,
     Relaxed_Initialization => Output,
     Pre                    =>
       Dist <= Pos
       and then Pos <= Output'Length
       and then Length <= Output'Length - Pos
       and then Output (Output'First .. Output'First + Pos - 1)'Initialized,
     Post                   =>
       Pos = Pos'Old + Length
       and then Output (Output'First .. Output'First + Pos - 1)'Initialized
       and then (if Output'Old'Initialized then Output'Initialized);

   procedure Copy_Back
     (Output : in out Byte_Array;
      Pos    : in out Natural;
      Dist   : Positive;
      Length : Natural)
   is
      Left  : Natural := Length;
      Src   : constant Natural := Pos - Dist;
      Chunk : Natural;
   begin
      if Dist >= Length then
         if Length > 0 then
            Output (Output'First + Pos .. Output'First + Pos + Length - 1) :=
              Output (Output'First + Src .. Output'First + Src + Length - 1);
         end if;
         Pos := Pos + Length;
      elsif Length <= Short_Copy then
         for K in 1 .. Length loop
            pragma Loop_Invariant (Pos = Pos'Loop_Entry + (K - 1));
            pragma
              Loop_Invariant
                (if Output'Loop_Entry'Initialized then Output'Initialized);
            pragma
              Loop_Invariant
                (Output (Output'First .. Output'First + Pos - 1)'Initialized);
            Output (Output'First + Pos) :=
              Output (Output'First + (Pos - Dist));
            Pos := Pos + 1;
         end loop;
      else
         while Left > 0 loop
            pragma Loop_Invariant (Src < Pos);
            pragma
              Loop_Invariant
                (if Output'Loop_Entry'Initialized then Output'Initialized);
            pragma
              Loop_Invariant
                (Output (Output'First .. Output'First + Pos - 1)'Initialized);
            pragma Loop_Invariant (Pos + Left = Pos'Loop_Entry + Length);
            pragma Loop_Variant (Decreases => Left);
            Chunk := Natural'Min (Left, Pos - Src);
            Output (Output'First + Pos .. Output'First + Pos + Chunk - 1) :=
              Output (Output'First + Src .. Output'First + Src + Chunk - 1);
            Pos := Pos + Chunk;
            Left := Left - Chunk;
         end loop;
      end if;
   end Copy_Back;

   ---------------------------------------------------------------------------
   --  The command loop (section 9.3)
   ---------------------------------------------------------------------------

   --  The number of consecutive commands that may neither read a bit nor
   --  write a byte before the decode gives up. The loop needs some such
   --  bound to terminate, because nothing in its state says that a command
   --  makes progress -- and stating it would be a proof about the format,
   --  not about this code. In fact none can stall: the only command that
   --  writes nothing is a dictionary word transformed to nothing, which needs
   --  a word id of at least 1024, and a distance coded in zero bits (a short
   --  or direct code, or the implicit one) names a word id of at most 119.
   --  The guard is defensive, and no input reaches it.
   Max_Stalled_Commands : constant := 2**16;

   procedure Decode_Commands
     (Input     : Byte_Array;
      Output    : in out Byte_Array;
      Work      : Workspace;
      Position  : in out Natural;
      Pos       : in out Natural;
      Window    : Window_Size;
      Ring      : in out Distance_Ring;
      Ring_Last : in out Ring_Slot;
      Blocks    : in out Block_States;
      Length    : Natural;
      NPostfix  : Postfix_Bits;
      NDirect   : Direct_Codes;
      Status    : out Status_Type)
   with
     Global => null,
     --  Kept out of line. Inlined into its one caller, as GCC does with a
     --  subprogram called once, the command loop measured about a quarter
     --  slower, once the readers it calls are themselves inlined (-gnatn).
     No_Inline,
     Pre    =>
       Groups_OK (Work, Distance_Alphabet (NPostfix, NDirect))
       and then Blocks_OK (Blocks)
       and then Pos <= Output'Length
       and then Length <= Output'Length - Pos,
     Post   => Pos <= Output'Length and then Position >= Position'Old;

   procedure Decode_Commands
     (Input     : Byte_Array;
      Output    : in out Byte_Array;
      Work      : Workspace;
      Position  : in out Natural;
      Pos       : in out Natural;
      Window    : Window_Size;
      Ring      : in out Distance_Ring;
      Ring_Last : in out Ring_Slot;
      Blocks    : in out Block_States;
      Length    : Natural;
      NPostfix  : Postfix_Bits;
      NDirect   : Direct_Codes;
      Status    : out Status_Type)
   is
      Distance_Limit : constant Alphabet_Size :=
        Distance_Alphabet (NPostfix, NDirect);

      Remaining  : Natural := Length;
      Stalled    : Natural range 0 .. Max_Stalled_Commands := 0;
      Start_Bit  : Natural;
      Start_Pos  : Natural;
      Cmd        : Symbol;
      Cell_Index : Natural range 0 .. 10;
      R          : Cell;
      Ins_Code   : Length_Code;
      Cpy_Code   : Length_Code;
      Extra      : Natural;
      Insert_Len : Natural;
      Copy_Len   : Natural;
      Lit        : Symbol;
      Tree_Id    : Tree_Index;
      Dist_Code  : Symbol;
      Dist       : Positive;
      Max_Dist   : Natural;
   begin
      Status := OK;
      while Remaining > 0 loop
         pragma Loop_Invariant (Blocks_OK (Blocks));
         pragma Loop_Invariant (Pos <= Output'Length);
         pragma Loop_Invariant (Remaining <= Output'Length - Pos);
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         pragma
           Loop_Variant
             (Decreases => Remaining,
              Increases => Position,
              Increases => Stalled);

         Start_Bit := Position;
         Start_Pos := Pos;

         --  The insert-and-copy symbol and the two lengths it codes.
         Next_Symbol_Of (Input, Position, Blocks (Command), Status);
         if Status /= OK then
            return;
         end if;
         Read_Symbol
           (Input,
            Position,
            Work.Command_Trees (Blocks (Command).Last),
            Max_Alphabet,
            Cmd,
            Status);
         if Status /= OK then
            return;
         end if;
         Cell_Index := Cmd / 64;
         R := (if Cell_Index >= 2 then Cell_Index - 2 else Cell_Index);
         Ins_Code := Insert_High (R) * 8 + (Cmd / 8) mod 8;
         Cpy_Code := Copy_High (R) * 8 + Cmd mod 8;
         Read (Input, Position, Insert_Extra (Ins_Code), Extra, Status);
         if Status /= OK then
            return;
         end if;
         Insert_Len := Insert_Base (Ins_Code) + Extra;
         Read (Input, Position, Copy_Extra (Cpy_Code), Extra, Status);
         if Status /= OK then
            return;
         end if;
         Copy_Len := Copy_Base (Cpy_Code) + Extra;

         --  The literals.
         if Insert_Len > Remaining then
            Status := Invalid_Command_Length;
            return;
         end if;
         for K in 1 .. Insert_Len loop
            pragma Loop_Invariant (Blocks_OK (Blocks));
            pragma Loop_Invariant (Pos <= Output'Length);
            pragma Loop_Invariant (Remaining = Remaining'Loop_Entry - (K - 1));
            pragma Loop_Invariant (Remaining <= Output'Length - Pos);
            pragma Loop_Invariant (Pos = Start_Pos + (K - 1));
            pragma Loop_Invariant (Position >= Position'Loop_Entry);

            Next_Symbol_Of (Input, Position, Blocks (Literal), Status);
            if Status /= OK then
               return;
            end if;
            Tree_Id :=
              Work.Literal_Map
                (Blocks (Literal).Last
                 * 64
                 + Literal_Context
                     (Work.Modes (Blocks (Literal).Last),
                      Byte_Before (Output, Pos, 1),
                      Byte_Before (Output, Pos, 2)));
            Read_Symbol
              (Input,
               Position,
               Work.Literal_Trees (Tree_Id),
               256,
               Lit,
               Status);
            if Status /= OK then
               return;
            end if;
            Output (Output'First + Pos) := Byte (Lit);
            Pos := Pos + 1;
            Remaining := Remaining - 1;
         end loop;

         --  A meta-block may end after the insert; the copy length of its
         --  last command is then ignored.
         exit when Remaining = 0;

         --  The distance.
         if Cell_Index < 2 then
            Dist := Ring (Ring_Last);
            Dist_Code := 0;
         else
            Next_Symbol_Of (Input, Position, Blocks (Distance), Status);
            if Status /= OK then
               return;
            end if;
            Tree_Id :=
              Work.Distance_Map
                (Blocks (Distance).Last
                 * 4
                 + (if Copy_Len >= 5 then 3 else Copy_Len - 2));
            Read_Symbol
              (Input,
               Position,
               Work.Distance_Trees (Tree_Id),
               Distance_Limit,
               Dist_Code,
               Status);
            if Status /= OK then
               return;
            end if;
            Decode_Distance
              (Input,
               Position,
               Dist_Code,
               NPostfix,
               NDirect,
               Ring,
               Ring_Last,
               Dist,
               Status);
            if Status /= OK then
               return;
            end if;
         end if;

         Max_Dist := Natural'Min (Pos, Window);

         if Dist > Max_Dist then
            --  A static-dictionary reference (section 8). The ring is not
            --  updated.
            if Copy_Len not in Dictionary.Word_Length then
               Status := Invalid_Dictionary_Reference;
               return;
            end if;
            declare
               Word  : Dictionary.Word_Buffer;
               Last  : Dictionary.Transformed_Length;
               Valid : Boolean;
            begin
               Dictionary.Transform_Word
                 (Copy_Len, Dist - Max_Dist - 1, Word, Last, Valid);
               if not Valid then
                  Status := Invalid_Dictionary_Reference;
                  return;
               end if;
               if Last > Remaining then
                  Status := Invalid_Command_Length;
                  return;
               end if;
               for K in 1 .. Last loop
                  pragma Loop_Invariant (Pos = Pos'Loop_Entry + (K - 1));
                  pragma
                    Loop_Invariant
                      (Remaining = Remaining'Loop_Entry - (K - 1));
                  pragma Loop_Invariant (Remaining <= Output'Length - Pos);
                  Output (Output'First + Pos) := Word (K);
                  Pos := Pos + 1;
                  Remaining := Remaining - 1;
               end loop;
            end;

         else
            --  A backward reference. Every distance coded explicitly,
            --  other than code 0, enters the ring.
            if Dist_Code /= 0 then
               Ring_Last := (Ring_Last + 1) mod 4;
               Ring (Ring_Last) := Dist;
            end if;
            if Copy_Len > Remaining then
               Status := Invalid_Command_Length;
               return;
            end if;
            Copy_Back (Output, Pos, Dist, Copy_Len);
            Remaining := Remaining - Copy_Len;
         end if;

         if Position = Start_Bit and then Pos = Start_Pos then
            if Stalled = Max_Stalled_Commands then
               Status := No_Progress;
               return;
            end if;
            Stalled := Stalled + 1;
         else
            Stalled := 0;
         end if;
      end loop;
   end Decode_Commands;

   ---------------------------------------------------------------------------
   --  Meta-blocks (section 9)
   ---------------------------------------------------------------------------

   procedure Read_Window_Bits
     (Input    : Byte_Array;
      Position : in out Natural;
      Window   : out Window_Size;
      Status   : out Status_Type)
   with Global => null, Post => Position >= Position'Old;

   procedure Read_Window_Bits
     (Input    : Byte_Array;
      Position : in out Natural;
      Window   : out Window_Size;
      Status   : out Status_Type)
   is
      Bits  : Natural;
      WBits : Natural range 10 .. 24;
   begin
      Window := Window_Size'First;
      Read (Input, Position, 1, Bits, Status);
      if Status /= OK then
         return;
      end if;
      if Bits = 0 then
         WBits := 16;
      else
         Read (Input, Position, 3, Bits, Status);
         if Status /= OK then
            return;
         end if;
         if Bits /= 0 then
            WBits := 17 + Bits;
         else
            Read (Input, Position, 3, Bits, Status);
            if Status /= OK then
               return;
            end if;
            if Bits = 1 then
               Status := Invalid_Window_Bits;
               return;
            end if;
            WBits := (if Bits = 0 then 17 else 8 + Bits);
         end if;
      end if;
      Window := Pow2 (WBits) - 16;
   end Read_Window_Bits;

   --  Skip Count whole bytes from a byte-aligned Position.
   procedure Skip_Bytes
     (Input    : Byte_Array;
      Position : in out Natural;
      Count    : Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Position mod 8 = 0 and then Input'Length <= Natural'Last / 8,
     Post   => Position >= Position'Old and then Position mod 8 = 0;

   procedure Skip_Bytes
     (Input    : Byte_Array;
      Position : in out Natural;
      Count    : Natural;
      Status   : out Status_Type) is
   begin
      if Count > Bytes_Left (Input, Position) then
         Status := Truncated_Input;
         return;
      end if;
      Position := Position + 8 * Count;
      Status := OK;
   end Skip_Bytes;

   --  An uncompressed meta-block: Length bytes straight from Input.
   procedure Copy_Uncompressed
     (Input    : Byte_Array;
      Output   : in out Byte_Array;
      Position : in out Natural;
      Pos      : in out Natural;
      Length   : Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    =>
       Position mod 8 = 0
       and then Input'Length <= Natural'Last / 8
       and then Pos <= Output'Length
       and then Length <= Output'Length - Pos,
     Post   => Pos <= Output'Length and then Position >= Position'Old;

   procedure Copy_Uncompressed
     (Input    : Byte_Array;
      Output   : in out Byte_Array;
      Position : in out Natural;
      Pos      : in out Natural;
      Length   : Natural;
      Status   : out Status_Type)
   is
      Start : constant Natural := Position / 8;
   begin
      if Length > Bytes_Left (Input, Position) then
         Status := Truncated_Input;
         return;
      end if;
      for K in 0 .. Length - 1 loop
         pragma Loop_Invariant (Pos = Pos'Loop_Entry + K);
         Output (Output'First + Pos) := Input (Input'First + Start + K);
         Pos := Pos + 1;
      end loop;
      Position := Position + 8 * Length;
      Status := OK;
   end Copy_Uncompressed;

   --  Transactional compressed header, shared by both APIs.
   procedure Read_Compressed_Header
     (Input    : Byte_Array;
      Work     : in out Workspace;
      Position : in out Natural;
      Blocks   : out Block_States;
      NPostfix : out Postfix_Bits;
      NDirect  : out Direct_Codes;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    =>
       (for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (Work.Command_Trees (K), Max_Alphabet)),
     Post   =>
       (for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (Work.Command_Trees (K), Max_Alphabet))
       and then Position >= Position'Old
       and then (if Status = OK
                 then
                   Blocks_OK (Blocks)
                   and then Groups_OK
                              (Work, Distance_Alphabet (NPostfix, NDirect)));

   procedure Read_Compressed_Header
     (Input    : Byte_Array;
      Work     : in out Workspace;
      Position : in out Natural;
      Blocks   : out Block_States;
      NPostfix : out Postfix_Bits;
      NDirect  : out Direct_Codes;
      Status   : out Status_Type)
   is
      Bits           : Natural;
      Literal_Trees  : Type_Count;
      Distance_Trees : Type_Count;
   begin
      NPostfix := 0;
      NDirect := 0;
      Blocks := [others => <>];
      for C in Category loop
         pragma
           Loop_Invariant
             (for all D in Category =>
                (if D < C
                 then Block_OK (Blocks (D))
                 else Blocks (D) = Blocks'Loop_Entry (D)));
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         Read_Block_Partition (Input, Position, Blocks (C), Status);
         if Status /= OK then
            return;
         end if;
      end loop;

      Read (Input, Position, 2, Bits, Status);
      if Status /= OK then
         return;
      end if;
      NPostfix := Bits;
      Read (Input, Position, 4, Bits, Status);
      if Status /= OK then
         return;
      end if;
      NDirect := Bits * Pow2 (NPostfix);

      for K in 0 .. Blocks (Literal).N - 1 loop
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         Read (Input, Position, 2, Bits, Status);
         if Status /= OK then
            return;
         end if;
         Work.Modes (K) := Bits;
      end loop;

      Read_Context_Map
        (Input,
         Position,
         Work.Literal_Map,
         64 * Blocks (Literal).N,
         Literal_Trees,
         Status);
      if Status /= OK then
         return;
      end if;
      Read_Context_Map
        (Input,
         Position,
         Work.Distance_Map,
         4 * Blocks (Distance).N,
         Distance_Trees,
         Status);
      if Status /= OK then
         return;
      end if;

      Read_Tree_Group
        (Input, Position, Work.Literal_Trees, Literal_Trees, 256, Status);
      if Status /= OK then
         return;
      end if;
      Read_Tree_Group
        (Input,
         Position,
         Work.Command_Trees,
         Blocks (Command).N,
         Max_Alphabet,
         Status);
      if Status /= OK then
         return;
      end if;

      --  The distance alphabet changes with every meta-block's NPOSTFIX and
      --  NDIRECT, so a tree left from an earlier one may hold symbols this
      --  one does not have. Empty them all before reading.
      for K in Tree_Index loop
         Clear (Work.Distance_Trees (K));
         pragma
           Loop_Invariant
             (for all J in 0 .. K =>
                Valid
                  (Work.Distance_Trees (J),
                   Distance_Alphabet (NPostfix, NDirect)));
      end loop;
      Read_Tree_Group
        (Input,
         Position,
         Work.Distance_Trees,
         Distance_Trees,
         Distance_Alphabet (NPostfix, NDirect),
         Status);
      if Status /= OK then
         return;
      end if;

   end Read_Compressed_Header;

   procedure Decode_Compressed
     (Input     : Byte_Array;
      Output    : in out Byte_Array;
      Work      : in out Workspace;
      Position  : in out Natural;
      Pos       : in out Natural;
      Window    : Window_Size;
      Ring      : in out Distance_Ring;
      Ring_Last : in out Ring_Slot;
      Length    : Natural;
      Status    : out Status_Type)
   with
     Global => null,
     Pre    =>
       (for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (Work.Command_Trees (K), Max_Alphabet))
       and then Pos <= Output'Length
       and then Length <= Output'Length - Pos,
     Post   =>
       (for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (Work.Command_Trees (K), Max_Alphabet))
       and then Pos <= Output'Length
       and then Position >= Position'Old;

   procedure Decode_Compressed
     (Input     : Byte_Array;
      Output    : in out Byte_Array;
      Work      : in out Workspace;
      Position  : in out Natural;
      Pos       : in out Natural;
      Window    : Window_Size;
      Ring      : in out Distance_Ring;
      Ring_Last : in out Ring_Slot;
      Length    : Natural;
      Status    : out Status_Type)
   is
      Blocks   : Block_States;
      NPostfix : Postfix_Bits;
      NDirect  : Direct_Codes;
   begin
      Read_Compressed_Header
        (Input, Work, Position, Blocks, NPostfix, NDirect, Status);
      if Status /= OK then
         return;
      end if;
      --  The block states are advanced in place rather than copied, and are
      --  of no further use once the meta-block's commands are decoded.
      pragma
        Warnings
          (GNATprove,
           Off,
           """Blocks"" is set by ""Decode_Commands"" but not used after the call",
           Reason => "updated in place to avoid a copy; dead afterwards");
      Decode_Commands
        (Input,
         Output,
         Work,
         Position,
         Pos,
         Window,
         Ring,
         Ring_Last,
         Blocks,
         Length,
         NPostfix,
         NDirect,
         Status);
      pragma
        Warnings
          (GNATprove,
           On,
           """Blocks"" is set by ""Decode_Commands"" but not used after the call");
   end Decode_Compressed;

   --  Empty every tree of the workspace, so that whatever an earlier decode
   --  left there is valid over any alphabet.
   procedure Clear_Trees (Work : in out Workspace)
   with
     Global => null,
     Post   =>
       (for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (Work.Command_Trees (K), Max_Alphabet));

   procedure Clear_Trees (Work : in out Workspace) is
   begin
      for K in Tree_Index loop
         Clear (Work.Literal_Trees (K));
         Clear (Work.Command_Trees (K));
         pragma
           Loop_Invariant
             (for all J in 0 .. K =>
                Valid (Work.Literal_Trees (J), 256)
                and then Valid (Work.Command_Trees (J), Max_Alphabet));
      end loop;
   end Clear_Trees;

   --  What a meta-block header announces.
   type Meta_Block_Kind is
     (Last_Empty,    --  ISLAST and ISLASTEMPTY: the stream ends here
      Metadata,      --  skipped, and already skipped by the header reader
      Uncompressed,  --  Length bytes stored after the header
      Compressed);   --  Length bytes coded after the header

   Max_Meta_Block_Length : constant := 2**24;

   --  Read a meta-block header (section 9.2). A metadata block is skipped
   --  here whole, padding and contents. Every header reads at least its
   --  ISLAST bit, which is the progress the meta-block loop counts on.
   procedure Read_Header
     (Input     : Byte_Array;
      Position  : in out Natural;
      Is_Last   : out Boolean;
      Kind      : out Meta_Block_Kind;
      Length    : out Natural;
      Status    : out Status_Type;
      Streaming : Boolean := False)
   with
     Global => null,
     Pre    => Input'Length <= Natural'Last / 8,
     Post   =>
       Length <= Max_Meta_Block_Length
       and then (if Kind /= Metadata then Length >= 1)
       and then (if Status = OK and then Kind = Metadata
                 then Position mod 8 = 0)
       and then (if Status = OK
                 then Position > Position'Old
                 else Position >= Position'Old);

   procedure Read_Header
     (Input     : Byte_Array;
      Position  : in out Natural;
      Is_Last   : out Boolean;
      Kind      : out Meta_Block_Kind;
      Length    : out Natural;
      Status    : out Status_Type;
      Streaming : Boolean := False)
   is
      Bits        : Natural;
      Nibbles     : Natural;
      Skip_Length : Natural;
   begin
      Is_Last := False;
      Kind := Last_Empty;
      Length := 1;

      Read (Input, Position, 1, Bits, Status);
      if Status /= OK then
         return;
      end if;
      Is_Last := Bits = 1;
      if Is_Last then
         Read (Input, Position, 1, Bits, Status);
         if Status /= OK or else Bits = 1 then
            return;
         end if;
      end if;

      Read (Input, Position, 2, Nibbles, Status);
      if Status /= OK then
         return;
      end if;

      if Nibbles = 3 then
         Kind := Metadata;
         Read (Input, Position, 1, Bits, Status);
         if Status /= OK then
            return;
         end if;
         if Bits /= 0 then
            Status := Invalid_Reserved_Bit;
            return;
         end if;
         Read (Input, Position, 2, Nibbles, Status);
         if Status /= OK then
            return;
         end if;
         Skip_Length := 0;
         for K in 0 .. Nibbles - 1 loop
            pragma Loop_Invariant (Skip_Length < Pow2 (8 * K));
            pragma Loop_Invariant (Position >= Position'Loop_Entry);
            Read (Input, Position, 8, Bits, Status);
            if Status /= OK then
               return;
            end if;
            if Bits = 0 and then K = Nibbles - 1 and then Nibbles > 1 then
               Status := Invalid_Meta_Block_Length;
               return;
            end if;
            Skip_Length := Skip_Length + Bits * Pow2 (8 * K);
         end loop;
         if Nibbles > 0 then
            Skip_Length := Skip_Length + 1;
         end if;
         Skip_Padding (Input, Position, Status);
         if Status /= OK then
            return;
         end if;
         if Streaming then
            Length := Skip_Length;
         else
            Skip_Bytes (Input, Position, Skip_Length, Status);
         end if;
         return;
      end if;

      Nibbles := Nibbles + 4;
      Length := 0;
      for K in 0 .. Nibbles - 1 loop
         pragma Loop_Invariant (Length < Pow2 (4 * K));
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         Read (Input, Position, 4, Bits, Status);
         if Status /= OK then
            Length := 1;
            return;
         end if;
         if Bits = 0 and then K = Nibbles - 1 and then Nibbles > 4 then
            Length := 1;
            Status := Invalid_Meta_Block_Length;
            return;
         end if;
         Length := Length + Bits * Pow2 (4 * K);
      end loop;
      Length := Length + 1;

      Kind := Compressed;
      if not Is_Last then
         Read (Input, Position, 1, Bits, Status);
         if Status /= OK then
            return;
         end if;
         if Bits = 1 then
            Kind := Uncompressed;
         end if;
      end if;
   end Read_Header;

   procedure Decompress
     (Input    : Byte_Array;
      Output   : in out Byte_Array;
      Work     : in out Workspace;
      Consumed : out Natural;
      Produced : out Natural;
      Status   : out Status_Type)
   is
      Position  : Natural := 0;
      Pos       : Natural := 0;
      Window    : Window_Size;
      Ring      : Distance_Ring := [16, 15, 11, 4];
      Ring_Last : Ring_Slot := 3;
      Is_Last   : Boolean;
      Kind      : Meta_Block_Kind;
      Length    : Natural;
   begin
      Consumed := 0;
      Produced := 0;
      if Input'Length > Natural'Last / 8 then
         Status := Input_Too_Large;
         return;
      end if;

      Clear_Trees (Work);

      Read_Window_Bits (Input, Position, Window, Status);
      if Status /= OK then
         return;
      end if;

      loop
         pragma
           Loop_Invariant
             (for all K in Tree_Index => Valid (Work.Literal_Trees (K), 256));
         pragma
           Loop_Invariant
             (for all K in Tree_Index =>
                Valid (Work.Command_Trees (K), Max_Alphabet));
         pragma Loop_Invariant (Pos <= Output'Length);
         pragma Loop_Invariant (Status = OK);
         pragma Loop_Variant (Increases => Position);

         Read_Header (Input, Position, Is_Last, Kind, Length, Status);
         exit when Status /= OK or else Kind = Last_Empty;

         if Kind in Uncompressed | Compressed then
            if Length > Output'Length - Pos then
               Status := Output_Too_Small;
               exit;
            end if;
            if Kind = Uncompressed then
               Skip_Padding (Input, Position, Status);
               exit when Status /= OK;
               Copy_Uncompressed
                 (Input, Output, Position, Pos, Length, Status);
            else
               Decode_Compressed
                 (Input,
                  Output,
                  Work,
                  Position,
                  Pos,
                  Window,
                  Ring,
                  Ring_Last,
                  Length,
                  Status);
            end if;
         end if;
         exit when Status /= OK or else Is_Last;
      end loop;

      if Status = OK then
         Skip_Padding (Input, Position, Status);
      end if;
      Produced := Pos;
      Consumed := Natural'Min (Position / 8, Input'Length);
   end Decompress;

   function Valid_State (State : Decoder) return Boolean
   is (State.History (1 .. State.Pos)'Initialized
       and then (for all K in Tree_Index =>
                   Valid (State.Work.Literal_Trees (K), 256))
       and then (for all K in Tree_Index =>
                   Valid (State.Work.Command_Trees (K), Max_Alphabet))
       and then (if State.Step
                    in Command_Header
                     | Literals
                     | Distance_Header
                     | Back_Copy
                     | Dictionary_Copy
                 then
                   Blocks_OK (State.Blocks)
                   and then Groups_OK
                              (State.Work,
                               Distance_Alphabet
                                 (State.NPostfix, State.NDirect)))
       and then (if State.Step
                    in Compressed_Header
                     | Command_Header
                     | Literals
                     | Distance_Header
                     | Back_Copy
                     | Dictionary_Copy
                     | Raw_Copy
                     | Skip_Metadata
                 then State.Remaining > 0)
       and then (if State.Step = Literals
                 then State.Insert_Len <= State.Remaining)
       and then (if State.Step in Literals | Distance_Header
                 then State.Copy_Len >= 2)
       and then (if State.Step = Back_Copy
                 then
                   State.Dist <= State.Pos
                   and then State.Dist <= State.Window
                   and then State.Copy_Len <= State.Remaining)
       and then (if State.Step = Dictionary_Copy
                 then
                   State.Word_Pos <= State.Word_Last
                   and then State.Word_Last - State.Word_Pos
                            <= State.Remaining)
       and then (if State.Step in Raw_Copy | Skip_Metadata
                 then State.Bit_Offset = 0));

   procedure Reset (State : in out Decoder) is
   begin
      Clear_Trees (State.Work);
      State.Pos := 0;
      State.Bit_Offset := 0;
      State.Step := Window_Header;
      State.Error := OK;
      State.Window := Window_Size'First;
      State.Ring := [16, 15, 11, 4];
      State.Ring_Last := 3;
      State.Blocks := [others => <>];
      State.NPostfix := 0;
      State.NDirect := 0;
      State.Remaining := 0;
      State.Is_Last := False;
      State.Insert_Len := 0;
      State.Copy_Len := 2;
      State.Implicit := False;
      State.Dist := 1;
      State.Word := [others => 0];
      State.Word_Pos := 0;
      State.Word_Last := 0;
      State.Stalled := 0;
   end Reset;

   procedure Process
     (State    : in out Decoder;
      Input    : Byte_Array;
      Output   : in out Byte_Array;
      Consumed : out Natural;
      Produced : out Natural;
      Status   : out Status_Type)
   is separate;

end Brotli.Decoding;
