with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with GNAT.OS_Lib;           use GNAT.OS_Lib;

package body Text_File_IO is
   function Load
     (Name : String; Limit : Natural; Allow_Nul : Boolean := False)
      return String
   is
      Input : File_Descriptor := Invalid_FD;
   begin
      if Name = "-" then
         Input := Standin;
      else
         Input := Open_Read (Name, Binary);
         if Input = Invalid_FD then
            raise Constraint_Error with "cannot open " & Name;
         end if;
      end if;
      return
        Read_Bytes (Input, Name, Limit, Allow_Nul, Close_After => Name /= "-");
   end Load;

   function Read_Bytes
     (Input       : File_Descriptor;
      Name        : String;
      Limit       : Natural;
      Allow_Nul   : Boolean := False;
      Close_After : Boolean := True) return String
   is
      Open   : Boolean := Close_After;
      Buffer : String (1 .. 65_536);
      Data   : Unbounded_String;
      N      : Integer;
   begin
      loop
         N := Read (Input, Buffer'Address, Buffer'Length);
         if N < 0 then
            raise Constraint_Error with "cannot read " & Name;
         end if;
         exit when N = 0;
         if Length (Data) > Limit - N then
            raise Constraint_Error with "input exceeds byte limit: " & Name;
         end if;
         if not Allow_Nul
           and then (for some C of Buffer (1 .. N) => C = ASCII.NUL)
         then
            raise Constraint_Error with "NUL byte in " & Name;
         end if;
         Append (Data, Buffer (1 .. N));
      end loop;
      if Open then
         Close (Input);
         Open := False;
      end if;
      return To_String (Data);
   exception
      when others =>
         if Open then
            Close (Input);
         end if;
         raise;
   end Read_Bytes;

   procedure Print (Bytes : String) is
      P : Natural := Bytes'First;
      N : Integer;
   begin
      while P <= Bytes'Last loop
         N := Write (Standout, Bytes (P)'Address, Bytes'Last - P + 1);
         if N <= 0 then
            raise Constraint_Error with "cannot write stdout";
         end if;
         P := P + N;
      end loop;
   end Print;

end Text_File_IO;
