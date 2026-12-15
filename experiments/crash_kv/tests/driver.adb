with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with Store;
with Clients;
with KV_Model;         use KV_Model;

procedure Driver with SPARK_Mode => Off is
begin
   if not Store.Valid then
      raise Program_Error with "invalid image";
   end if;
   if Argument_Count > 0 then
      if Argument (1) = "recover" then
         Store.Recover;
      elsif Argument (1) = "commit" then
         Store.Commit ([for I in Key => Value'Value (Argument (I + 1))]);
      elsif Argument (1) = "replace" then
         Clients.Replace
           (Key'Value (Argument (2)), Value'Value (Argument (3)));
      elsif Argument (1) = "swap" then
         Clients.Swap (Key'Value (Argument (2)), Key'Value (Argument (3)));
      elsif Argument (1) = "transfer" then
         Clients.Transfer
           (Key'Value (Argument (2)),
            Key'Value (Argument (3)),
            Value'Value (Argument (4)));
      elsif Argument (1) = "batch" then
         declare
            Changes : Clients.Edits (1 .. (Argument_Count - 1) / 2);
         begin
            for I in Changes'Range loop
               Changes (I) :=
                 (Key'Value (Argument (2 * I)),
                  Value'Value (Argument (2 * I + 1)));
            end loop;
            Clients.Batch (Changes);
         end;
      else
         Store.Put (Key'Value (Argument (1)), Value'Value (Argument (2)));
      end if;
   end if;
   for V of Store.View loop
      Put (Value'Image (V));
   end loop;
   New_Line;
end Driver;
