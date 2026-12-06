with Ada.Characters.Handling;
with Ada.Containers.Indefinite_Ordered_Sets;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Git_Patches;           use Git_Patches;
with GNAT.OS_Lib;
with Interfaces.C;          use Interfaces.C;
with Interfaces.C.Strings;
with System;
with Text_File_IO;
with Unified_Syntax;

package body Patch_Trees is
   use type System.Address;
   use type Interfaces.C.Strings.chars_ptr;
   package Paths is new Ada.Containers.Indefinite_Ordered_Sets (String);
   function Open_Tree (Name : char_array; Tree : out System.Address) return int
   with Import, Convention => C, External_Name => "sp_open_tree";
   function Inspect
     (Tree                       : System.Address;
      Name                       : char_array;
      Action, Old_Mode, New_Mode : int;
      Input                      : out int) return int
   with Import, Convention => C, External_Name => "sp_inspect";
   function Save_Result
     (Tree, Bytes : System.Address; Length : size_t) return int
   with Import, Convention => C, External_Name => "sp_save_result";
   function Publish
     (Tree : System.Address; Failed : out Interfaces.C.Strings.chars_ptr)
      return int
   with Import, Convention => C, External_Name => "sp_publish";
   function Close_Tree (Tree : System.Address; Success : int) return int
   with Import, Convention => C, External_Name => "sp_close_tree";

   function Stale_Error (Code : int) return int
   with Import, Convention => C, External_Name => "sp_stale_error";

   procedure Check (Code : int; Name : String) is
   begin
      if Code /= 0 then
         raise Constraint_Error
           with
             Name & ": " & GNAT.OS_Lib.Errno_Message (Err => Integer (Code));
      end if;
   end Check;

   procedure Register (Files : in out Paths.Set; Name : String) is
      Start : Positive := Name'First;
   begin
      if (for some C of Name => C = ASCII.NUL) then
         raise Rejected with "NUL in file path";
      end if;
      for I in Name'First .. Name'Last + 1 loop
         if I > Name'Last or else Name (I) = '/' then
            declare
               Part : constant String := Name (Start .. I - 1);
            begin
               if Part = ""
                 or else Part = "."
                 or else Part = ".."
                 or else Ada.Characters.Handling.To_Lower (Part) = ".git"
                 or else (Start = Name'First
                          and then Ada.Strings.Fixed.Index
                                     (Part, ".spark-patch-")
                                   = Start)
               then
                  raise Rejected with "unsafe patch path: " & Name;
               end if;
            end;
            if I <= Name'Last
              and then Files.Contains (Name (Name'First .. I - 1))
            then
               raise Rejected with "file used as directory: " & Name;
            end if;
            Start := I + 1;
         end if;
      end loop;
      declare
         Next : constant Paths.Cursor := Files.Ceiling (Name & "/");
      begin
         if Files.Contains (Name)
           or else (Paths.Has_Element (Next)
                    and then Ada.Strings.Fixed.Index
                               (Paths.Element (Next), Name & "/")
                             = 1)
         then
            raise Rejected with "overlapping patch paths: " & Name;
         end if;
      end;
      Files.Insert (Name);
   end Register;

   procedure With_Tree
     (Directory   : String;
      Prepare     : not null access procedure (Tree : System.Address);
      Conditional : Boolean := False)
   is
      Tree   : System.Address := System.Null_Address;
      Failed : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.Null_Ptr;
      Code   : int;
   begin
      Check (Open_Tree (To_C (Directory), Tree), Directory);
      Prepare (Tree);
      Code := Publish (Tree, Failed);
      if Conditional and then Stale_Error (Code) /= 0 then
         raise Stale with "file changed during publication";
      end if;
      if Code /= 0 then
         Check
           (Code,
            (if Failed = Interfaces.C.Strings.Null_Ptr
             then Directory
             else Interfaces.C.Strings.Value (Failed)));
      end if;
      Code := Close_Tree (Tree, 1);
      Tree := System.Null_Address;
      Check (Code, Directory);
   exception
      when others =>
         if Tree /= System.Null_Address then
            Check (Close_Tree (Tree, 0), Directory);
         end if;
         raise;
   end With_Tree;

   procedure Replace_If (Directory, Name, Expected, Replacement : String) is
      procedure Prepare (Tree : System.Address) is
         Files       : Paths.Set;
         Input, Code : int;
      begin
         Register (Files, Name);
         Code :=
           Inspect (Tree, To_C (Name), File_Action'Pos (Modify), 0, 0, Input);
         if Code < 0 then
            raise Stale with "file removed or changed kind";
         end if;
         Check (Code, Name);
         if Text_File_IO.Read_Bytes
              (GNAT.OS_Lib.File_Descriptor (Input),
               Name,
               Unified_Syntax.Max_Input)
           /= Expected
         then
            raise Stale with "file contents changed";
         end if;
         Check
           (Save_Result (Tree, Replacement'Address, Replacement'Length), Name);
      end Prepare;
   begin
      With_Tree (Directory, Prepare'Access, Conditional => True);
   end Replace_If;

   procedure Apply (Directory, Patch : String) is
      procedure Prepare (Tree : System.Address) is
         Files  : Paths.Set;
         Cursor : Positive := 1;
         Code   : int;
         procedure Plan (File : File_Change; Name : String) is
            Input : int;
         begin
            if File.Old_Name /= File.New_Name then
               raise Rejected
                 with "directory mode requires matching paths: " & Name;
            end if;
            Register (Files, Name);
            Code :=
              Inspect
                (Tree,
                 To_C (Name),
                 File_Action'Pos (File.Action),
                 int (File.Old_Mode),
                 int (File.New_Mode),
                 Input);
            if Code < 0 then
               raise Rejected
                 with
                   Name
                   & ": "
                   & GNAT.OS_Lib.Errno_Message (Err => Integer (-Code));
            end if;
            Check (Code, Name);
            declare
               Old : constant String :=
                 (if Input < 0
                  then ""
                  else
                    Text_File_IO.Read_Bytes
                      (GNAT.OS_Lib.File_Descriptor (Input),
                       Name,
                       Unified_Syntax.Max_Input));
            begin
               declare
                  Bytes : constant String :=
                    Git_Patches.Apply (Old, Patch, File);
               begin
                  Check
                    (Save_Result (Tree, Bytes'Address, Bytes'Length), Name);
               end;
            exception
               when Rejected =>
                  raise Rejected with Name & ": patch does not apply";
            end;
         end Plan;
      begin
         while Cursor <= Patch'Last loop
            declare
               File : File_Change;
            begin
               Next (Patch, Cursor, File);
               Plan (File, To_String (File.New_Name));
            end;
         end loop;
      end Prepare;
   begin
      With_Tree (Directory, Prepare'Access);
   end Apply;
end Patch_Trees;
