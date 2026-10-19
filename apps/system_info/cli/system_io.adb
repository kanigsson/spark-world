with Ada.Text_IO;
with GNAT.OS_Lib;
with Ion.Text;

package body System_IO is
   use Ion;
   use GNAT.OS_Lib;
   use Ada.Strings.Unbounded;
   procedure Diagnostic (Tool, Message : String) is
      B    : String (1 .. 16_384) := [others => ' '];
      Used : Natural := 0;
      St   : Status_Type := OK;
   begin
      Ion.Text.Quoted (Message, '"', B, Used, St, Byte_Mode => True);
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         Tool
         & ": "
         & (if St = OK and Used >= 2
            then B (2 .. Used - 1)
            else "diagnostic exceeds display limit"));
   end Diagnostic;
   procedure Send (Data : String) is
      Done : Natural := 0;
      N    : Integer;
   begin
      while Done < Data'Length loop
         N :=
           Write
             (Standout, Data (Data'First + Done)'Address, Data'Length - Done);
         if N > 0 then
            Done := Done + N;
         elsif Errno = 4 then
            null;
         elsif Errno = 32 then
            raise Broken_Pipe;
         else
            raise IO_Error with "cannot write stdout";
         end if;
      end loop;
   end Send;
   procedure Emit (Data : String; Table : Symbols.Table) is
      B    : String (1 .. 1_048_576) := [others => ' '];
      Used : Natural := 0;
      St   : Status_Type := OK;
   begin
      Symbols.Write_Table (Table, B, Used, St);
      if St /= OK then
         raise IO_Error with "RESOURCE_LIMIT: symbol table";
      end if;
      Send (Version_Marker);
      Send (B (1 .. Used));
      Send (Data);
   end Emit;
   procedure Read_File
     (Path   : String;
      Limit  : Positive;
      Data   : out Unbounded_String;
      Result : out Read_Result)
   is
      B    : String (1 .. Limit + 1);
      Used : Natural := 0;
      FD   : File_Descriptor := Invalid_FD;
      N    : Integer;
   begin
      Data := Null_Unbounded_String;
      Result := Unavailable;
      FD := Open_Read (Path, Binary);
      if FD = Invalid_FD then
         if Errno in 2 | 3 then
            Result := Missing;
         end if;
         return;
      end if;
      loop
         N :=
           Read
             (FD, B (Used + 1)'Address, Natural'Min (65_536, B'Length - Used));
         if N < 0 then
            if Errno /= 4 then
               if Errno in 2 | 3 then
                  Result := Missing;
               end if;
               exit;
            end if;
         elsif N = 0 then
            Data := To_Unbounded_String (B (1 .. Used));
            Result := Read_OK;
            exit;
         else
            Used := Used + N;
            if Used > Limit then
               Result := Too_Large;
               exit;
            end if;
         end if;
      end loop;
      Close (FD);
      FD := Invalid_FD;
   exception
      when others =>
         if FD /= Invalid_FD then
            Close (FD);
         end if;
         raise;
   end Read_File;
end System_IO;
