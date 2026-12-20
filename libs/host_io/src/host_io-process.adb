with Ada.Command_Line;
with Ada.Environment_Variables;

package body Host_IO.Process
  with SPARK_Mode => Off
is
   procedure Argument_Count (Count : out Natural) is
   begin
      Count := Ada.Command_Line.Argument_Count;
   end Argument_Count;

   procedure Argument
     (Index  : Natural;
      Buffer : in out String;
      Length : out Natural;
      Result : out Status) is
   begin
      if Index = 0 then
         Deliver (Ada.Command_Line.Command_Name, Buffer, Length, Result);
      elsif Index > Ada.Command_Line.Argument_Count then
         Length := 0;
         Result := Missing;
      else
         Deliver (Ada.Command_Line.Argument (Index), Buffer, Length, Result);
      end if;
   end Argument;

   procedure Variable
     (Name   : String;
      Buffer : in out String;
      Length : out Natural;
      Result : out Status) is
   begin
      if not Valid_Key (Name) then
         Length := 0;
         Result := Invalid_Name;
         return;
      end if;
      declare
         Value : constant String := Ada.Environment_Variables.Value (Name);
      begin
         Deliver (Value, Buffer, Length, Result);
      end;
   exception
      when Constraint_Error =>
         Length := 0;
         Result := Missing;
   end Variable;

   procedure Set_Exit_Status (Code : Exit_Code) is
   begin
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Exit_Status (Code));
   end Set_Exit_Status;
end Host_IO.Process;
