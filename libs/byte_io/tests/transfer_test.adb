with Ada.Command_Line;
with Byte_IO; use Byte_IO;

procedure Transfer_Test is
   Buffer : String (11 .. 131_090) := [others => '#'];
   Used   : Natural := 1;
   R      : Read_Status;
   W      : Write_Status;
begin
   if Ada.Command_Line.Argument_Count > 0 then
      Write_All (1, Buffer, Used, W);
      pragma Assert (W = Write_Error and Used = 4096);
      return;
   end if;
   Read_Some (-1, Buffer, Used, 2, R);
   pragma Assert (R = Read_Error and Used = 1);
   Write_All (-1, "", W);
   pragma Assert (W = Complete);
   Write_All (-1, "x", W);
   pragma Assert (W = Write_Error);
   loop
      Read_Some (0, Buffer, Used, Buffer'Length - 1, R);
      exit when R = End_Of_Input;
      pragma Assert (R = Progress);
      pragma
        Assert (Buffer (Buffer'First) = '#' and Buffer (Buffer'Last) = '#');
      Write_All (1, Buffer (Buffer'First + 1 .. Buffer'First + Used - 1), W);
      pragma Assert (W = Complete);
      Used := 1;
   end loop;
   pragma Assert (Used = 1);
   Buffer := [others => 'x'];
   Write_All (1, Buffer (11 .. 131_090), W);
   pragma Assert (W = Complete);
end Transfer_Test;
