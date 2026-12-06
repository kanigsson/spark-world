with Ada.Command_Line; use Ada.Command_Line;
with Ada.Exceptions;
with Ada.Text_IO;
with Git_Patches;
with Patch_Trees;
with Text_File_IO;
with Unified_Syntax;

procedure Spark_Patch_Cli is
   procedure Run (Old, Patch : String) is
      File   : Git_Patches.File_Change;
      Cursor : Positive := 1;
   begin
      if Git_Patches.Is_Git (Patch) then
         Git_Patches.Next (Patch, Cursor, File);
         if Cursor <= Patch'Last then
            raise Git_Patches.Rejected with "expected a single file patch";
         end if;
         Text_File_IO.Print (Git_Patches.Apply (Old, Patch, File));
      else
         Text_File_IO.Print (Git_Patches.Apply (Old, Patch));
      end if;
   end Run;

   First : Positive := 1;
begin
   if Argument_Count = 1 and then Argument (1) = "--help" then
      Ada.Text_IO.Put_Line ("Usage: spark-patch [--] OLD PATCH");
      Ada.Text_IO.Put_Line ("       spark-patch --directory ROOT PATCH");
      Ada.Text_IO.Put_Line
        ("Apply Git or unified text patches to regular files beneath ROOT.");
      Ada.Text_IO.Put_Line
        ("Write the patched bytes to stdout. '-' reads stdin once.");
      Ada.Text_IO.Put_Line
        ("Maximum bytes per input:" & Unified_Syntax.Max_Input'Image);
      Ada.Text_IO.Put_Line
        ("Exit: 0 applied, 1 rejected, 2 input or output error.");
      return;
   end if;
   if Argument_Count > 0 and then Argument (1) = "--directory" then
      if Argument_Count /= 3 then
         raise Constraint_Error with "expected --directory ROOT PATCH";
      end if;
      Patch_Trees.Apply
        (Argument (2),
         Text_File_IO.Load
           (Argument (3), Unified_Syntax.Max_Input, Allow_Nul => True));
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
   when E : Git_Patches.Rejected =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "spark-patch: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (1);
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "spark-patch: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (2);
end Spark_Patch_Cli;
