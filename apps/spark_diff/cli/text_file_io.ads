package Text_File_IO is
   function Load
     (Name : String; Limit : Natural; Allow_Nul : Boolean := False)
      return String;
   procedure Print (Bytes : String);
end Text_File_IO;
