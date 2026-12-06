with Ada.Command_Line; use Ada.Command_Line;
with Ada.Exceptions;
with Ada.Text_IO;
with Text_File_IO;
with Unified_Patches;
with Unified_Syntax;

procedure Spark_Patch_Cli is
   procedure Run (Old, Patch : String) is
      type String_Access is access String;
      Output : constant String_Access :=
        new String (1 .. Old'Length + Patch'Length);
      Result : Unified_Patches.Outcome;
   begin
      Unified_Patches.Apply (Old, Patch, Output.all, Result);
      if Result.Success then
         Text_File_IO.Print (Output (1 .. Result.Length));
      else
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error, "spark-patch: patch does not apply");
         Set_Exit_Status (1);
      end if;
   end Run;

   First : Positive := 1;
begin
   if Argument_Count = 1 and then Argument (1) = "--help" then
      Ada.Text_IO.Put_Line ("Usage: spark-patch [--] OLD PATCH");
      Ada.Text_IO.Put_Line
        ("Write the patched bytes to stdout. '-' reads stdin once.");
      Ada.Text_IO.Put_Line
        ("Maximum bytes per input:" & Unified_Syntax.Max_Input'Image);
      Ada.Text_IO.Put_Line
        ("Exit: 0 applied, 1 rejected, 2 input or output error.");
      return;
   end if;
   if Argument_Count > 0 and then Argument (1) = "--" then
      First := 2;
   end if;
   if Argument_Count /= First + 1 then
      raise Constraint_Error with "expected OLD PATCH";
   end if;
   if Argument (First) = "-" and then Argument (First + 1) = "-" then
      raise Constraint_Error with "stdin may be used only once";
   end if;
   declare
      Old   : constant String :=
        Text_File_IO.Load (Argument (First), Unified_Syntax.Max_Input);
      Patch : constant String :=
        Text_File_IO.Load
          (Argument (First + 1), Unified_Syntax.Max_Input, Allow_Nul => True);
   begin
      Run (Old, Patch);
   end;
exception
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "spark-patch: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (2);
end Spark_Patch_Cli;
