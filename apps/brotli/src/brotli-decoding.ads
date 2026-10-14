--  Brotli.Decoding -- one-shot decoding of a Brotli stream (RFC 7932).

with Brotli.Prefix_Codes;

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

end Brotli.Decoding;
