with Ada.Command_Line;
with GNAT.OS_Lib;
with Ion;            use Ion;
with Ion.Builders;
with System_Records; use System_Records;
with Ion.Symbols;

procedure Records_Driver is
   Data         : String (11 .. 65547);
   Output       : String (1 .. 262_144) := [others => ' '];
   Used         : Natural := 0;
   N            : Integer;
   Item         : Process_Info;
   St           : Status_Type;
   P            : Builders.State;
   procedure Send (Bytes : String) is
      Done  : Natural := 0;
      Count : Integer;
   begin
      while Done < Bytes'Length loop
         Count :=
           GNAT.OS_Lib.Write
             (GNAT.OS_Lib.Standout,
              Bytes (Bytes'First + Done)'Address,
              Bytes'Length - Done);
         if Count <= 0 then
            raise Program_Error with "test output failed";
         end if;
         Done := Done + Count;
      end loop;
   end Send;
   Table_Buffer : String (1 .. 65_536) := [others => ' '];
   Table_Used   : Natural := 0;
begin
   loop
      exit when Used = Data'Length;
      N :=
        GNAT.OS_Lib.Read
          (GNAT.OS_Lib.Standin,
           Data (Data'First + Used)'Address,
           Data'Length - Used);
      exit when N <= 0;
      Used := Used + N;
   end loop;
   Parse_Stat (Data (Data'First .. Data'First + Used - 1), Item, St);
   if St = OK then
      Encode_Process
        (Data (Data'First .. Data'First + Used - 1),
         Item,
         4096,
         False,
         0,
         False,
         False,
         "",
         Output,
         P,
         St);
   end if;
   if St = OK then
      Symbols.Write_Table (P.Table, Table_Buffer, Table_Used, St);
      if St /= OK then
         raise Program_Error with "test symbol table failed";
      end if;
      Send (Version_Marker);
      Send (Table_Buffer (1 .. Table_Used));
      Send (Output (1 .. P.Used));
   else
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Records_Driver;
