with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;
with Interfaces.C;     use Interfaces.C;
with Auth_OS;
with Auth_Service;

procedure Spark_Auth is
begin
   Set_Exit_Status (Failure);
   if Argument_Count /= 3 or else Auth_OS.Init < 0 then
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "Usage: spark_auth APP CONFIG RUNTIME_DIR|--check");
      return;
   end if;
   Auth_Service.Load (Argument (1), Argument (2));
   if Argument (3) = "--check" then
      Set_Exit_Status (Success);
   elsif Auth_OS.Serve (To_C (Argument (3))) /= 0 then
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "cannot start private listeners");
   end if;
exception
   when others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "invalid instance configuration");
end Spark_Auth;
