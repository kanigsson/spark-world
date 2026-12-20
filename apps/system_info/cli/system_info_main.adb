with Ada.Command_Line;
with Ada.Containers;
with Ada.Containers.Indefinite_Vectors;
with Ada.Containers.Vectors;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Command_Options;
with Command_Protocol;      use Command_Protocol;
with GNAT.Directory_Operations;
with Interfaces.C;
with Ion;                   use Ion;
with Ion.Builders;
with System_IO;
with System_Records;        use System_Records;

package body System_Info_Main is
   procedure Run (Environment : Boolean) is
      use type Ada.Containers.Count_Type;
      use type Word;
      use type Interfaces.C.int;
      use type System_IO.Read_Result;
      use type GNAT.Directory_Operations.Dir_Type;
      M                     : Mode :=
        (if Environment then Environment_Text else Process_Basic);
      Help, Type_Info       : Boolean := False;
      Args                  : Command_Options.Cursor;
      Total                 : constant Natural :=
        Ada.Command_Line.Argument_Count;
      Help_Option           : constant Option_Descriptor :=
        (T ("help"),
         'h',
         T ("Emit structured help without reading input."),
         False,
         False,
         T (""));
      Type_Option           : constant Option_Descriptor :=
        (T ("type"),
         Character'Val (0),
         T ("Describe normal output without querying the system."),
         False,
         False,
         T (""));
      Options               : constant Option_Array :=
        [Help_Option,
         Type_Option,
         (T (if Environment then "raw" else "args"),
          Character'Val (0),
          T
            (if Environment
             then "Emit names and values as blobs; changes the output type."
             else
               "Include available arguments as raw/text records; changes the output type."),
          False,
          True,
          T (""))];
      Info                  : constant Command_Descriptor :=
        (T (Command_Name (M)),
         T
           (if Environment
            then "Emit environment variables as structured Ion records."
            else
              "Emit a Linux procfs process snapshot as structured Ion records."),
         T
           (if Environment
            then "ion-env [--raw] [--help | --type] [--] [NAME ...]"
            else "ion-proc [--args] [--help | --type] [--] [PID ...]"),
         T (if Environment then "NAME" else "PID"),
         T
           (if Environment
            then
              "Select variables; default is all variables, sorted by name. Missing names are errors."
            else
              "Select positive process IDs; default is all visible processes, sorted by PID."),
         T
           (if Environment
            then "all environment variables"
            else "all visible processes"),
         True);
      Examples              : constant Text_Array :=
        [T
           (if Environment
            then "ion-env PATH | ion-display"
            else "ion-proc --args | ion-display"),
         T
           (if Environment
            then "ion-env | ion-where 'name == ""PATH""' | ion-display"
            else
              "ion-proc | ion-where 'resident_bytes > 104857600' | ion-display")];
      package Strings is new
        Ada.Containers.Indefinite_Vectors (Positive, String);
      Operands              : Strings.Vector;
      type Buffer_Access is access String;
      Buffer                : Buffer_Access :=
        new String'(1 .. 4 * 1024 * 1024 => ' ');
      Build                 : Builders.State;
      St                    : Status_Type := OK;
      Max_Items             : constant := 100_000;
      Max_Item_Bytes        : constant := 1024 * 1024;
      Max_Environment_Bytes : constant := 16 * 1024 * 1024;
      procedure Error (Message : String) is
      begin
         System_IO.Diagnostic (Command_Name (M), Message);
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end Error;
      procedure Check_Emit is
      begin
         if St /= OK or Build.Depth /= 0 then
            Error (Status_Type'Image (St) & ": cannot encode output record");
         else
            System_IO.Emit (Buffer (1 .. Build.Used), Build.Table);
         end if;
      end Check_Emit;
      procedure Environment_Output is
         type Binding is record
            Name, Value : Unbounded_String;
         end record;
         function Less (A, B : Binding) return Boolean
         is (A.Name < B.Name);
         package Bindings is new Ada.Containers.Vectors (Positive, Binding);
         package Sort is new Bindings.Generic_Sorting ("<" => Less);
         Items : Bindings.Vector;
         Bytes : Natural := 0;
         procedure Save (Name, Value : String) is
         begin
            if Name'Length > Max_Item_Bytes
              or else Value'Length > Max_Item_Bytes
              or else Items.Length >= Ada.Containers.Count_Type (Max_Items)
              or else Name'Length + Value'Length
                      > Max_Environment_Bytes - Bytes
            then
               Error ("RESOURCE_LIMIT: environment snapshot");
               return;
            end if;
            Bytes := Bytes + Name'Length + Value'Length;
            Items.Append
              (Binding'
                 (To_Unbounded_String (Name), To_Unbounded_String (Value)));
         end Save;
      begin
         if Operands.Is_Empty then
            Ada.Environment_Variables.Iterate (Save'Access);
         else
            for Name of Operands loop
               if Ada.Environment_Variables.Exists (Name) then
                  Save (Name, Ada.Environment_Variables.Value (Name));
               else
                  Error ("environment variable does not exist: " & Name);
               end if;
            end loop;
         end if;
         Sort.Sort (Items);
         System_IO.Send (Version_Marker);
         for Item of Items loop
            Build := (others => <>);
            St := OK;
            Encode_Environment
              (To_String (Item.Name),
               To_String (Item.Value),
               M = Environment_Raw,
               Buffer.all,
               Build,
               St);
            if St = Invalid_Data then
               Error
                 ("invalid UTF-8 in selected environment variable; use --raw");
            else
               Check_Emit;
            end if;
         end loop;
      end Environment_Output;
      procedure Process_Output is
         package IDs is new Ada.Containers.Vectors (Positive, Positive);
         package Sort is new IDs.Generic_Sorting;
         Items       : IDs.Vector;
         Page_Size_C : Interfaces.C.int;
         function Get_Page_Size return Interfaces.C.int
         with Import, Convention => C, External_Name => "getpagesize";
         Directory   : GNAT.Directory_Operations.Dir_Type;
         Opened      : Boolean := False;
         Name_Buffer : String (1 .. 4096);
         Last        : Natural;
         Number      : Word;
         procedure Add (PID : Positive) is
         begin
            if Items.Length = Ada.Containers.Count_Type (Max_Items) then
               raise System_IO.IO_Error with "RESOURCE_LIMIT: process count";
            end if;
            Items.Append (PID);
         end Add;
         procedure One (PID : Positive) is
            Image                        : constant String :=
              Positive'Image (PID);
            Root                         : constant String :=
              "/proc/" & Image (Image'First + 1 .. Image'Last);
            Data, Status_Data, Args_Data : Unbounded_String;
            Result                       : System_IO.Read_Result;
            Item                         : Process_Info;
            UID                          : Word := 0;
            UID_Known, Args_Known        : Boolean := False;
            Pos, First, Stop             : Natural;
            procedure Failure (Message : String) is
            begin
               Error ("PID" & Image & ": " & Message);
            end Failure;
         begin
            System_IO.Read_File (Root & "/stat", 65_536, Data, Result);
            if Result /= System_IO.Read_OK or Length (Data) = 0 then
               if (Result = System_IO.Missing
                   or else (Result = System_IO.Read_OK and Length (Data) = 0))
                 and Operands.Is_Empty
               then
                  return;
               end if;
               Failure
                 ("cannot read process stat ("
                  & System_IO.Read_Result'Image (Result)
                  & ")");
               return;
            end if;
            Parse_Stat (To_String (Data), Item, St);
            if St /= OK or Item.PID /= Word (PID) then
               Failure ("invalid process stat");
               return;
            end if;
            System_IO.Read_File
              (Root & "/status", 65_536, Status_Data, Result);
            if Result = System_IO.Read_OK then
               declare
                  Text : constant String := To_String (Status_Data);
               begin
                  Pos := 1;
                  while Pos <= Text'Length loop
                     Stop := Pos;
                     while Stop <= Text'Length
                       and then Text (Stop) /= Character'Val (10)
                     loop
                        Stop := Stop + 1;
                     end loop;
                     if Stop - Pos >= 4 and then Text (Pos .. Pos + 3) = "Uid:"
                     then
                        First := Pos + 4;
                        while First < Stop
                          and then Text (First) in ' ' | Character'Val (9)
                        loop
                           First := First + 1;
                        end loop;
                        Pos := First;
                        while Pos < Stop and then Text (Pos) in '0' .. '9' loop
                           Pos := Pos + 1;
                        end loop;
                        Unsigned (Text (First .. Pos - 1), UID, St);
                        UID_Known := St = OK;
                        exit;
                     end if;
                     Pos := Stop + 1;
                  end loop;
               end;
            end if;
            if M = Process_Args then
               System_IO.Read_File
                 (Root & "/cmdline", Max_Item_Bytes, Args_Data, Result);
               Args_Known := Result = System_IO.Read_OK;
               if Result = System_IO.Too_Large then
                  Failure ("RESOURCE_LIMIT: command line");
               end if;
            end if;
            Build := (others => <>);
            St := OK;
            Encode_Process
              (To_String (Data),
               Item,
               Word (Page_Size_C),
               UID_Known,
               UID,
               M = Process_Args,
               Args_Known,
               To_String (Args_Data),
               Buffer.all,
               Build,
               St);
            Check_Emit;
         end One;
      begin
         if Operands.Is_Empty then
            GNAT.Directory_Operations.Open (Directory, "/proc");
            Opened := True;
            loop
               GNAT.Directory_Operations.Read (Directory, Name_Buffer, Last);
               exit when Last = 0;
               Unsigned (Name_Buffer (1 .. Last), Number, St);
               if St = OK and then Number in 1 .. Word (Positive'Last) then
                  Add (Positive (Number));
               end if;
            end loop;
            GNAT.Directory_Operations.Close (Directory);
            Opened := False;
         else
            for Arg of Operands loop
               Unsigned (Arg, Number, St);
               Add (Positive (Number));
            end loop;
         end if;
         Sort.Sort (Items);
         Page_Size_C := Get_Page_Size;
         if Page_Size_C <= 0 then
            raise System_IO.IO_Error with "cannot determine page size";
         end if;
         System_IO.Send (Version_Marker);
         for J in Items.First_Index .. Items.Last_Index loop
            if J = Items.First_Index or else Items (J) /= Items (J - 1) then
               One (Items (J));
            end if;
         end loop;
      exception
         when others =>
            if Opened then
               GNAT.Directory_Operations.Close (Directory);
            end if;
            raise;
      end Process_Output;
   begin
      while Args.Consumed < Total loop
         declare
            Arg   : constant String :=
              Ada.Command_Line.Argument (Args.Consumed + 1);
            Item  : constant Command_Options.Decision :=
              Command_Options.Step
                (Options, Arg, Args, Total, Command_Options.As_Operand);
            Value : Word;
         begin
            Args := Item.After;
            case Item.Kind is
               when Command_Options.Separator                               =>
                  null;

               when Command_Options.Unknown | Command_Options.Missing_Value =>
                  raise System_IO.IO_Error with "unknown option " & Arg;

               when Command_Options.Switch                                  =>
                  case Item.Index is
                     when 1      =>
                        Help := True;

                     when 2      =>
                        Type_Info := True;

                     when 3      =>
                        M :=
                          (if Environment
                           then Environment_Raw
                           else Process_Args);

                     when others =>
                        raise System_IO.IO_Error with "unknown option " & Arg;
                  end case;

               when Command_Options.Operand                                 =>
                  if Environment then
                     if Arg'Length = 0 then
                        raise System_IO.IO_Error
                          with "empty environment variable name";
                     end if;
                     for C of Arg loop
                        if C = '=' then
                           raise System_IO.IO_Error
                             with
                               "environment variable names cannot contain =";
                        end if;
                     end loop;
                  else
                     Unsigned (Arg, Value, St);
                     if St /= OK or else Value not in 1 .. Word (Positive'Last)
                     then
                        raise System_IO.IO_Error
                          with "expected a positive process ID";
                     end if;
                  end if;
                  if Operands.Length >= Ada.Containers.Count_Type (Max_Items)
                  then
                     raise System_IO.IO_Error
                       with "RESOURCE_LIMIT: operand count";
                  end if;
                  Operands.Append (Arg);
            end case;
         end;
      end loop;
      if Help and Type_Info then
         raise System_IO.IO_Error
           with "--help and --type are mutually exclusive";
      end if;
      if Help then
         Command_Protocol.Help
           (Info, Options, Examples, Buffer.all, Build, St);
         Check_Emit;
      elsif Type_Info then
         St := OK;
         Describe (M, Buffer.all, Build, St);
         Check_Emit;
      elsif Environment then
         Environment_Output;
      else
         Process_Output;
      end if;
   exception
      when System_IO.Broken_Pipe =>
         null;
      when E : others =>
         Error (Ada.Exceptions.Exception_Message (E));
   end Run;
end System_Info_Main;
