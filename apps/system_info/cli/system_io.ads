with Ada.Strings.Unbounded;
with Ion.Symbols;

package System_IO is
   IO_Error    : exception;
   Broken_Pipe : exception;
   procedure Diagnostic (Tool, Message : String);
   procedure Send (Data : String);
   procedure Emit (Data : String; Table : Ion.Symbols.Table);
   type Read_Result is (Read_OK, Missing, Unavailable, Too_Large);
   procedure Read_File
     (Path   : String;
      Limit  : Positive;
      Data   : out Ada.Strings.Unbounded.Unbounded_String;
      Result : out Read_Result);
end System_IO;
