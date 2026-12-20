with GNAT.OS_Lib;
with Ion.Reader;
with Ion.Documents;
with Ion.Symbols;

package Ion_Tool_IO is
   IO_Error    : exception;
   Broken_Pipe : exception;
   procedure Diagnostic (Tool, Message : String);
   procedure Send (Data : String);
   procedure Emit (Data : String; Table : Ion.Symbols.Table);
   --  Decode one complete top-level encoding. End_Stream means that
   --  only symbol or version state changed, with no application value.
   procedure Decode_Value
     (Data   : String;
      R      : in out Ion.Reader.State;
      D      : out Ion.Documents.Document;
      Status : out Ion.Status_Type);
   procedure Read_Value
     (FD     : GNAT.OS_Lib.File_Descriptor;
      Buffer : in out String;
      R      : in out Ion.Reader.State;
      D      : out Ion.Documents.Document;
      Used   : out Natural;
      EOF    : out Boolean;
      Status : out Ion.Status_Type);
end Ion_Tool_IO;
