with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with Store;
with KV_Model;         use KV_Model;

procedure Driver with SPARK_Mode => Off is
begin
   if not Store.Valid then
      raise Program_Error with "invalid image";
   end if;
   if Argument_Count > 0 then
      if Argument (1) = "recover" then
         Store.Recover;
      else
         Store.Put (Key'Value (Argument (1)), Value'Value (Argument (2)));
      end if;
   end if;
   for V of Store.View loop
      Put (Value'Image (V));
   end loop;
   New_Line;
end Driver;
