with Ada.Command_Line;
with Ada.Containers;
with Ada.Containers.Indefinite_Vectors;
with Ada.Directories;
with Ada.Text_IO;
with Command_Options;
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
   Args                 : Command_Options.Cursor;
   Total                : constant Natural := Ada.Command_Line.Argument_Count;
   Buffer, Table_Buffer : String (1 .. 65_536) := [others => ' '];
   P                    : Builders.State;
   Last_Symbol_Count    : Natural := 0;
   Status               : Status_Type := OK;
   Started              : Boolean := False;
   Max_Tree_Depth       : constant := 48; -- Includes the operand root.
   Max_Tree_Nodes       : constant := 100_000;
   Max_Tree_Bytes       : constant := 16 * 1024 * 1024;
   type Buffer_Access is access String;
   Tree_Buffer          : Buffer_Access;
   Node_Budget_Used     : Natural := 1;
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
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "ion-files: " & Message);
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
   procedure Emit (Data : String) is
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
      Send (Data (Data'First .. Data'First + P.Used - 1));
   end Emit;

   function Is_Link (Path : String) return Boolean is
      Last : Natural := Path'Last;
   begin
      if Path'Length = 0 then
         return False;
      end if;
      --  A trailing separator must not turn a symlink operand into an
      --  implicit request to follow it. Keep the original spelling on wire.
      while Last > Path'First and then Path (Last) = '/' loop
         Last := Last - 1;
      end loop;
      return GNAT.OS_Lib.Is_Symbolic_Link (Path (Path'First .. Last));
   end Is_Link;

   procedure Inspect
     (Path         : String;
      K            : out Entry_Kind;
      Size         : out Word;
      Known, Found : out Boolean) is
   begin
      Size := 0;
      Known := False;
      Found := True;
      if Is_Link (Path) then
         K := Symlink;
      elsif GNAT.OS_Lib.Is_Directory (Path) then
         K := Directory;
      elsif GNAT.OS_Lib.Is_Regular_File (Path) then
         K := Regular_File;
      elsif Ada.Directories.Exists (Path) then
         K := Special;
      else
         K := Special;
         Found := False;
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
   exception
      when Ada.Directories.Name_Error | Ada.Directories.Use_Error =>
         K := Special;
         Found := False;
         Path_Error (Path, "cannot inspect entry");
   end Inspect;

   procedure Emit_Entry (Path : String) is
      K            : Entry_Kind;
      Size         : Word;
      Known, Found : Boolean;
   begin
      Inspect (Path, K, Size, Known, Found);
      if not Found then
         return;
      end if;
      Builders.Clear (P);
      Status := OK;
      Files_Records.Encode
        (Path, K, Enabled (Metadata_Option), Known, Size, Buffer, P, Status);
      Emit (Buffer);
   end Emit_Entry;

   function Join (Parent, Child : String) return String
   is (Parent
       & (if Parent'Length > 0 and then Parent (Parent'Last) = '/'
          then ""
          else "/")
       & Child);

   procedure Read_Children
     (Path     : String;
      Limit    : Natural;
      Children : out Names.Vector;
      Complete : out Boolean)
   is
      use GNAT.Directory_Operations;
      Dir  : Dir_Type;
      Name : String (1 .. 4096);
      Last : Natural;
   begin
      Complete := False;
      Open (Dir, Path);
      loop
         Read (Dir, Name, Last);
         exit when Last = 0;
         if Last = Name'Length then
            Close (Dir);
            Children.Clear;
            Path_Error (Path, "RESOURCE_LIMIT: directory name");
            return;
         end if;
         if Name (1 .. Last) /= "."
           and then Name (1 .. Last) /= ".."
           and then (Enabled (All_Option) or Name (1) /= '.')
         then
            if Children.Length >= Ada.Containers.Count_Type (Limit) then
               Close (Dir);
               Children.Clear;
               Path_Error (Path, "RESOURCE_LIMIT: directory listing");
               return;
            end if;
            Children.Append (Name (1 .. Last));
         end if;
      end loop;
      Close (Dir);
      Sort_Names.Sort (Children);
      Complete := True;
   exception
      when Directory_Error =>
         if Is_Open (Dir) then
            Close (Dir);
         end if;
         Children.Clear;
         Path_Error (Path, "cannot read directory");
   end Read_Children;

   --  Bounded recursion belongs to the ordinary-Ada OS adapter. The pure
   --  encoding operations it calls remain inside the Silver boundary.
   procedure Tree_Entry
     (Path : String; Depth : Positive; Complete : out Boolean)
   is
      K                            : Entry_Kind;
      Size                         : Word;
      Known, Found, Child_Complete : Boolean;
      Children                     : Names.Vector;
   begin
      Complete := False;
      Inspect (Path, K, Size, Known, Found);
      if not Found then
         return;
      end if;
      Files_Records.Open_Node
        (Path,
         K,
         Enabled (Metadata_Option),
         Known,
         Size,
         Tree_Buffer.all,
         P,
         Status);
      Complete := True;
      if K = Directory and Status = OK then
         if Depth = Max_Tree_Depth then
            Complete := False;
            Path_Error (Path, "RESOURCE_LIMIT: tree depth");
         else
            --  Reserve all discovered names, including pending siblings in
            --  ancestor frames. This bounds retained name storage as well
            --  as the number of emitted nodes.
            Read_Children
              (Path, Max_Tree_Nodes - Node_Budget_Used, Children, Complete);
            Node_Budget_Used := Node_Budget_Used + Natural (Children.Length);
            for Child of Children loop
               exit when Status /= OK;
               Tree_Entry (Join (Path, Child), Depth + 1, Child_Complete);
               Complete := Complete and Child_Complete;
            end loop;
         end if;
      end if;
      Files_Records.Close_Node (K, Complete, Tree_Buffer.all, P, Status);
   end Tree_Entry;

   procedure List (Path : String) is
      Children : Names.Vector;
      Complete : Boolean;
   begin
      if Enabled (Tree_Option) then
         Builders.Clear (P);
         Status := OK;
         Node_Budget_Used := 1;
         Tree_Entry (Path, 1, Complete);
         Emit (Tree_Buffer.all);
      elsif Is_Link (Path) or else not GNAT.OS_Lib.Is_Directory (Path) then
         Emit_Entry (Path);
      else
         Read_Children (Path, 1_000_000, Children, Complete);
         for Child of Children loop
            Emit_Entry (Join (Path, Child));
         end loop;
      end if;
   end List;
begin
   for J in Options'Range loop
      Enabled (J) := Options (J).Default;
   end loop;
   while Args.Consumed < Total loop
      declare
         Arg  : constant String :=
           Ada.Command_Line.Argument (Args.Consumed + 1);
         Item : constant Command_Options.Decision :=
           Command_Options.Step (Options, Arg, Args, Total);
      begin
         Args := Item.After;
         case Item.Kind is
            when Command_Options.Separator                               =>
               null;

            when Command_Options.Switch                                  =>
               Enabled (Item.Index) := True;

            when Command_Options.Operand                                 =>
               Operands.Append (Arg);

            when Command_Options.Unknown | Command_Options.Missing_Value =>
               Error ("unknown option; see --help");
               return;
         end case;
      end;
   end loop;
   if Enabled (Help_Option) and Enabled (Type_Option) then
      Error ("--help and --type are mutually exclusive");
      return;
   elsif Enabled (Help_Option) then
      Command_Protocol.Help (Info, Options, Examples, Buffer, P, Status);
      Emit (Buffer);
   elsif Enabled (Type_Option) then
      Files_Records.Describe
        (Enabled (Metadata_Option), Enabled (Tree_Option), Buffer, P, Status);
      Emit (Buffer);
   else
      if Enabled (Tree_Option) then
         Tree_Buffer := new String'(1 .. Max_Tree_Bytes => ' ');
      end if;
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
