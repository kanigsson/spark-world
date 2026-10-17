with Ada.Command_Line;
with Ada.Containers;
with Ada.Containers.Indefinite_Vectors;
with Ada.Directories;
with Ada.Text_IO;
with Command_Protocol;
with Files_Description;
with Files_Records;
with GNAT.Directory_Operations;
with GNAT.OS_Lib;
with Ion;
with Ion.Builders;
with Ion.Symbols;
with Ion.Text;

procedure Files is
   use Ion;
   use Command_Protocol;
   use Files_Description;
   use Files_Records;
   use type Ada.Containers.Count_Type;
   package Names is new Ada.Containers.Indefinite_Vectors (Positive, String);
   package Sort_Names is new Names.Generic_Sorting;
   Operands             : Names.Vector;
   type Flags is array (Options'Range) of Boolean;
   Enabled              : Flags;
   End_Options          : Boolean := False;
   Buffer, Table_Buffer : String (1 .. 65_536) := [others => ' '];
   P                    : Builders.State;
   Last_Symbol_Count    : Natural := 0;
   Status               : Status_Type := OK;
   Started              : Boolean := False;
   Broken_Pipe          : exception;
   Output_Error         : exception;

   procedure Send (Data : String) is
      Done  : Natural := 0;
      Count : Integer;
   begin
      while Done < Data'Length loop
         Count :=
           GNAT.OS_Lib.Write
             (GNAT.OS_Lib.Standout,
              Data (Data'First + Done)'Address,
              Data'Length - Done);
         if Count <= 0 then
            if GNAT.OS_Lib.Errno = 4 then
               null;
            elsif GNAT.OS_Lib.Errno = 32 then
               raise Broken_Pipe;
            else
               raise Output_Error;
            end if;
         else
            Done := Done + Count;
         end if;
      end loop;
   end Send;
   procedure Error (Message : String) is
   begin
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "files: " & Message);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end Error;
   procedure Path_Error (Path, Message : String) is
      Quoted : String (1 .. 16_384) := [others => ' '];
      N      : Natural := 0;
      S      : Status_Type := OK;
   begin
      Ion.Text.Quoted (Path, '"', Quoted, N, S, Byte_Mode => True);
      Error
        ((if S = OK then Quoted (1 .. N) else "<path too long>")
         & ": "
         & Message);
   end Path_Error;
   procedure Emit is
      N : Natural := 0;
   begin
      if Status = OK and P.Depth /= 0 then
         Status := Invalid_Data;
      end if;
      if Status /= OK then
         Error ("cannot encode output: " & Status_Type'Image (Status));
         return;
      end if;
      if not Started then
         Send (Version_Marker);
         Started := True;
      end if;
      if P.Table.Count /= Last_Symbol_Count then
         Symbols.Write_Table (P.Table, Table_Buffer, N, Status);
         if Status /= OK then
            Error ("RESOURCE_LIMIT: symbol table");
            return;
         end if;
         Send (Table_Buffer (1 .. N));
         Last_Symbol_Count := P.Table.Count;
      end if;
      Send (Buffer (1 .. P.Used));
   end Emit;

   procedure Emit_Entry (Path : String) is
      K     : Entry_Kind;
      Size  : Word := 0;
      Known : Boolean := False;
   begin
      if GNAT.OS_Lib.Is_Symbolic_Link (Path) then
         K := Symlink;
      elsif GNAT.OS_Lib.Is_Directory (Path) then
         K := Directory;
      elsif GNAT.OS_Lib.Is_Regular_File (Path) then
         K := Regular_File;
      elsif Ada.Directories.Exists (Path) then
         K := Special;
      else
         Path_Error (Path, "entry does not exist or cannot be accessed");
         return;
      end if;
      if Enabled (Metadata_Option) and K = Regular_File then
         begin
            Size := Word (Ada.Directories.Size (Path));
            Known := True;
         exception
            when Ada.Directories.Name_Error | Ada.Directories.Use_Error =>
               Path_Error (Path, "cannot read file size");
         end;
      end if;
      Builders.Clear (P);
      Status := OK;
      Files_Records.Encode
        (Path, K, Enabled (Metadata_Option), Known, Size, Buffer, P, Status);
      Emit;
   exception
      when Ada.Directories.Name_Error | Ada.Directories.Use_Error =>
         Path_Error (Path, "cannot inspect entry");
   end Emit_Entry;

   procedure List (Path : String) is
      use GNAT.Directory_Operations;
      Dir      : Dir_Type;
      Children : Names.Vector;
      Name     : String (1 .. 4096);
      Last     : Natural;
      function Join (Child : String) return String
      is (Path
          & (if Path'Length > 0 and then Path (Path'Last) = '/'
             then ""
             else "/")
          & Child);
   begin
      if GNAT.OS_Lib.Is_Symbolic_Link (Path)
        or else not GNAT.OS_Lib.Is_Directory (Path)
      then
         Emit_Entry (Path);
         return;
      end if;
      Open (Dir, Path);
      loop
         Read (Dir, Name, Last);
         exit when Last = 0;
         if Last = Name'Length or Children.Length >= 1_000_000 then
            Close (Dir);
            Path_Error (Path, "RESOURCE_LIMIT: directory listing");
            return;
         end if;
         if Name (1 .. Last) /= "."
           and then Name (1 .. Last) /= ".."
           and then (Enabled (All_Option) or Name (1) /= '.')
         then
            Children.Append (Name (1 .. Last));
         end if;
      end loop;
      Close (Dir);
      Sort_Names.Sort (Children);
      for Child of Children loop
         Emit_Entry (Join (Child));
      end loop;
   exception
      when Directory_Error =>
         if Is_Open (Dir) then
            Close (Dir);
         end if;
         Path_Error (Path, "cannot read directory");
   end List;
begin
   for J in Options'Range loop
      Enabled (J) := Options (J).Default;
   end loop;
   for J in 1 .. Ada.Command_Line.Argument_Count loop
      declare
         Arg   : constant String := Ada.Command_Line.Argument (J);
         Found : Natural;
      begin
         if not End_Options and Arg = "--" then
            End_Options := True;
         elsif not End_Options
           and then Arg'Length > 1
           and then Arg (Arg'First) = '-'
         then
            Found := Find (Options, Arg);
            if Found = 0 then
               Error ("unknown option; see --help");
               return;
            end if;
            Enabled (Found) := True;
         else
            Operands.Append (Arg);
         end if;
      end;
   end loop;
   if Enabled (Help_Option) and Enabled (Type_Option) then
      Error ("--help and --type are mutually exclusive");
      return;
   elsif Enabled (Help_Option) then
      Command_Protocol.Help (Info, Options, Examples, Buffer, P, Status);
      Emit;
   elsif Enabled (Type_Option) then
      Files_Records.Describe (Enabled (Metadata_Option), Buffer, P, Status);
      Emit;
   else
      Send (Version_Marker);
      Started := True;
      if Operands.Is_Empty then
         List (".");
      else
         for Path of Operands loop
            List (Path);
         end loop;
      end if;
   end if;
exception
   when Broken_Pipe =>
      null;
   when Output_Error =>
      Error ("cannot write stdout");
end Files;
