--  Brotli.Decoding -- streaming and one-shot Brotli decoding (RFC 7932).

with Brotli.Prefix_Codes;
with Brotli.Dictionary;

package Brotli.Decoding
  with SPARK_Mode => On
is

   --  The trees and context maps of a meta-block: about three megabytes,
   --  almost all of it the 768 prefix codes the format allows, each with its
   --  lookup table. A caller allocates one, wherever that is affordable, and
   --  passes it to every decode; it carries nothing from one decode to the
   --  next. Never declare one on a stack.
   type Workspace is limited private;

   --  Decode the stream at the start of Input into Output.
   --
   --  Consumed is the number of bytes of Input the stream occupied, Produced
   --  the number of bytes written to Output. Bytes of Input after the stream
   --  are not looked at; whether they are an error is the caller's business.
   --
   --  Output_Too_Small means a meta-block did not fit in what was left of
   --  Output. The stream does not record its total size, so a caller that
   --  does not know a bound retries with a larger Output. Output is `in out`
   --  so that a caller need not initialize it; bytes beyond Produced may have
   --  been written.
   procedure Decompress
     (Input    : Byte_Array;
      Output   : in out Byte_Array;
      Work     : in out Workspace;
      Consumed : out Natural;
      Produced : out Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Post   => Consumed <= Input'Length and then Produced <= Output'Length;

   --  Resumable decoder. Allocate off the task stack (about 36 MB).
   --  Storage is bounded independently of stream length. Call Reset before
   --  first use; subsequent resets reuse storage without clearing history.
   type Decoder is limited private with Relaxed_Initialization;

   function Valid_State (State : Decoder) return Boolean
   with Ghost, Global => null;

   procedure Reset (State : in out Decoder)
   with Global => null, Post => Valid_State (State);

   --  Process as much as possible. OK means end of stream, Need_Input and
   --  Need_Output are resumable; every other status is terminal until Reset.
   --  Retain Input (Input'First + Consumed .. Input'Last), append more bytes
   --  on Need_Input, and pass that suffix again. A partial byte is deliberately
   --  NOT consumed. Headers are transactional: a caller may need to accumulate
   --  up to 2 MB of input, but never a whole stream or meta-block payload.
   --  On Need_Input at EOF the stream is truncated. Output bytes are final,
   --  including on error. No bytes after the stream are consumed.
   procedure Process
     (State    : in out Decoder;
      Input    : Byte_Array;
      Output   : in out Byte_Array;
      Consumed : out Natural;
      Produced : out Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Valid_State (State),
     Post   =>
       Valid_State (State)
       and then Consumed <= Input'Length
       and then Produced <= Output'Length;

private

   Max_Trees : constant := 256;

   subtype Tree_Index is Natural range 0 .. Max_Trees - 1;

   type Tree_Group is array (Tree_Index) of Prefix_Codes.Tree;

   Literal_Map_Size  : constant := 64 * Max_Trees;
   Distance_Map_Size : constant := 4 * Max_Trees;

   type Context_Map is array (Natural range <>) of Tree_Index
   with Component_Size => 8;

   subtype Context_Mode is Natural range 0 .. 3;

   type Mode_Array is array (Tree_Index) of Context_Mode
   with Component_Size => 8;

   type Workspace is limited record
      Literal_Trees  : Tree_Group;
      Command_Trees  : Tree_Group;
      Distance_Trees : Tree_Group;
      Literal_Map    : Context_Map (0 .. Literal_Map_Size - 1) :=
        [others => 0];
      Distance_Map   : Context_Map (0 .. Distance_Map_Size - 1) :=
        [others => 0];
      Modes          : Mode_Array := [others => 0];
   end record;

   Max_Window      : constant := 2**24 - 16;
   subtype Window_Size is Positive range 2**10 - 16 .. Max_Window;
   subtype Ring_Value is Positive range 1 .. Max_Window;
   subtype Ring_Slot is Natural range 0 .. 3;
   type Distance_Ring is array (Ring_Slot) of Ring_Value;
   subtype Postfix_Bits is Natural range 0 .. 3;
   subtype Direct_Codes is Natural range 0 .. 120;
   type Category is (Literal, Command, Distance);
   subtype Type_Count is Positive range 1 .. Max_Trees;
   Max_Block_Count : constant := 16_625 + 2**24 - 1;
   type Block_State is record
      N          : Type_Count := 1;
      Last       : Tree_Index := 0;
      Second     : Tree_Index := 1;
      Count      : Natural range 0 .. Max_Block_Count := 0;
      Type_Tree  : Prefix_Codes.Tree;
      Count_Tree : Prefix_Codes.Tree;
   end record;
   type Block_States is array (Category) of Block_State;

   type Phase is
     (Window_Header,
      Meta_Header,
      Compressed_Header,
      Command_Header,
      Literals,
      Distance_Header,
      Back_Copy,
      Dictionary_Copy,
      Raw_Copy,
      Skip_Metadata,
      Final_Padding,
      Finished,
      Failed);

   --  Linear history makes bulk copies possible, including overlapping LZ
   --  copies. Compact only when full; retaining one window in a two-window
   --  buffer amortizes the move instead of moving a window on every call.
   History_Size : constant := 2 * Max_Window;
   type History_Array is new Byte_Array with Relaxed_Initialization;
   --  Scalar/pending-command state is separate from the large arrays so a
   --  command batch can keep a local cursor, committing it only on return.
   --  History writes then cannot alias its counters in the generated code.
   type Stream_Cursor is record
      Pos        : Natural range 0 .. History_Size := 0;
      Bit_Offset : Natural range 0 .. 7 := 0;
      Step       : Phase := Window_Header;
      Error      : Status_Type := OK;
      Window     : Window_Size := Window_Size'First;
      Ring       : Distance_Ring := [16, 15, 11, 4];
      Ring_Last  : Ring_Slot := 3;
      NPostfix   : Postfix_Bits := 0;
      NDirect    : Direct_Codes := 0;
      Remaining  : Natural range 0 .. 2**24 := 0;
      Is_Last    : Boolean := False;
      Insert_Len : Natural := 0;
      Copy_Len   : Natural := 2;
      Implicit   : Boolean := False;
      Dist       : Positive := 1;
      Word_Pos   : Natural := 0;
      Word_Last  : Dictionary.Transformed_Length := 0;
      Stalled    : Natural range 0 .. 2**16 := 0;
   end record;

   type Decoder is limited record
      Work    : Workspace;
      History : History_Array (1 .. History_Size);
      Blocks  : Block_States;
      Word    : Dictionary.Word_Buffer := [others => 0];
      Cursor  : Stream_Cursor;
   end record;

end Brotli.Decoding;
