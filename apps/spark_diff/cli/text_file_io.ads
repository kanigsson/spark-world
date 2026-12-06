with GNAT.OS_Lib;

package Text_File_IO is
   function Load
     (Name : String; Limit : Natural; Allow_Nul : Boolean := False)
      return String;
   function Read_Bytes
     (Input       : GNAT.OS_Lib.File_Descriptor;
      Name        : String;
      Limit       : Natural;
      Allow_Nul   : Boolean := False;
      Close_After : Boolean := True) return String;
   procedure Print (Bytes : String);
end Text_File_IO;
