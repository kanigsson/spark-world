with Ada.Text_IO; use Ada.Text_IO;
with Ada.Environment_Variables;
with GNAT.OS_Lib;

package body Device
  with SPARK_Mode => Off
is
   package Numbers is new Integer_IO (Integer);
   Cut  : Integer := -1;
   Step : Natural := 0;
   procedure Save is
      F : File_Type;
   begin
      Create (F, Out_File, Ada.Environment_Variables.Value ("KV_IMAGE"));
      for X of D loop
         Numbers.Put (F, X);
         New_Line (F);
      end loop;
      Close (F);
   end Save;
   procedure Crash_Point is
   begin
      if Step = Cut then
         Save;
         GNAT.OS_Lib.OS_Exit (77);
      end if;
      Step := Step + 1;
   end Crash_Point;
   procedure Write (A : Address; V : Word) is
   begin
      Crash_Point;
      D (A) := V;
      Save;
      Crash_Point;
   end Write;
begin
   if Ada.Environment_Variables.Exists ("KV_CUT") then
      Cut := Integer'Value (Ada.Environment_Variables.Value ("KV_CUT"));
   end if;
   if Ada.Environment_Variables.Exists ("KV_IMAGE") then
      declare
         F : File_Type;
         X : Integer;
      begin
         begin
            Open (F, In_File, Ada.Environment_Variables.Value ("KV_IMAGE"));
            for A in Address loop
               Numbers.Get (F, X);
               D (A) := X;
            end loop;
            Close (F);
         exception
            when Name_Error =>
               Save;
         end;
      end;
   end if;
end Device;
