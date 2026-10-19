with Ada.Command_Line;
with Ada.Containers;
with Ada.Containers.Indefinite_Vectors;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Command_Protocol;
with GNAT.OS_Lib;
with Interfaces.C;
with Ion;
with Ion.Builders;
with Ion.Numbers;
with Ion.Binary;
with Ion.Documents;
with Ion.Reader;
with Ion.Symbols;
with Ion_Tool_IO;
with Stream_Types;
with Stream_Types.Wire;
with System;

procedure Ion_Check is
   use Ion;
   use GNAT.OS_Lib;
   use Command_Protocol;
   use type System.Address;
   use type Ada.Containers.Count_Type;
   package Arguments is new
     Ada.Containers.Indefinite_Vectors (Positive, String);
   type Stage is record
      Args : Arguments.Vector;
   end record;
   type Stages is array (1 .. 32) of Stage;
   Commands             : Stages;
   Count                : Positive range 1 .. 32 := 1;
   Run, Help, Type_Info : Boolean := False;
   A                    : Stream_Types.Arena;
   Signature, Pipeline  : Stream_Types.Scheme;
   St                   : Status_Type := OK;
   type Buffer_Access is access String;
   type Document_Access is access Documents.Document;
   Buffer               : Buffer_Access := new String'(1 .. 1_048_576 => ' ');
   D                    : Document_Access := new Documents.Document;
   Build                : Builders.State;
   Info                 : constant Command_Descriptor :=
     (T ("ion-check"),
      T ("Check quantified command signatures before running a pipeline."),
      T ("ion-check [--run] COMMAND [ARG ...] :: COMMAND [ARG ...] ..."),
      T ("COMMAND"),
      T
        ("Stages are separated by ::. --run executes only after every type contract checks."),
      T (""),
      True);
   Options              : constant Option_Array :=
     [(T ("help"), 'h', T ("Emit structured help."), False, False, T ("")),
      (T ("type"),
       Character'Val (0),
       T ("Describe checker output, or the composed pipeline with --run."),
       False,
       False,
       T ("")),
      (T ("run"),
       Character'Val (0),
       T ("Execute the checked pipeline; changes the output type."),
       False,
       True,
       T (""))];
   Examples             : constant Text_Array :=
     [T
        ("ion-check ion-files --metadata . :: ion-require size :: ion-where 'size > 1048576' :: ion-display")];
   function Temp_File return System.Address
   with Import, Convention => C, External_Name => "tmpfile";
   function File_Number (File : System.Address) return Interfaces.C.int
   with Import, Convention => C, External_Name => "fileno";
   function Close_File (File : System.Address) return Interfaces.C.int
   with Import, Convention => C, External_Name => "fclose";
   procedure Query (Index : Positive) is
      R                 : Reader.State;
      Temp              : System.Address := System.Null_Address;
      FD                : File_Descriptor;
      Path              : GNAT.OS_Lib.String_Access;
      Process, Finished : Process_Id := Invalid_Pid;
      Success, EOF      : Boolean;
      Used              : Natural;
      Node              : Documents.Node_ID;
      Ignored           : Interfaces.C.int;
      Argv              :
        Argument_List (1 .. Natural (Commands (Index).Args.Length));

      End_Options : Boolean := False;
      function F
        (Parent : Documents.Node_ID; Name : String) return Documents.Node_ID
      is (Documents.Field (D.all, R.Symbol_Table, Parent, Name));
      function Scalar (N : Documents.Node_ID; K : Kind) return Boolean
      is (N /= 0
          and then N <= D.Count
          and then D.Nodes (N).Value.Value_Kind = K
          and then not D.Nodes (N).Value.Is_Null
          and then D.Nodes (N).Value.Annotation_Count = 0);
      function Atom (N : Documents.Node_ID) return String is
         SID    : Natural;
         Status : Status_Type;
      begin
         if not Scalar (N, Symbol_Kind) then
            return "";
         end if;
         Ion.Numbers.UInt
           (Slice
              (Buffer (1 .. Used),
               D.Nodes (N).Value.First,
               D.Nodes (N).Value.Length),
            SID,
            Status);
         if Status /= OK
           or else not Symbols.Exists (R.Symbol_Table, SID)
           or else not Symbols.Known (R.Symbol_Table, SID)
         then
            return "";
         end if;
         return Symbols.Text (R.Symbol_Table, SID);
      end Atom;
      procedure Check_Envelope is
         E        : constant Ion.Binary.Event := D.Nodes (1).Value;
         Version  : Natural;
         Status   : Status_Type;
         In_Node  : constant Documents.Node_ID := F (1, "stdin");
         Out_Node : constant Documents.Node_ID := F (1, "stdout");
         V        : constant Documents.Node_ID := F (1, "protocol_version");
      begin
         if E.Value_Kind /= Struct_Kind
           or else E.Is_Null
           or else E.Annotation_Count /= 1
           or else not Symbols.Exists (R.Symbol_Table, E.Annotations (1))
           or else not Symbols.Known (R.Symbol_Table, E.Annotations (1))
           or else Symbols.Text (R.Symbol_Table, E.Annotations (1))
                   /= "command_type_v2"
         then
            raise Ion_Tool_IO.IO_Error
              with "expected command_type_v2 contract";
         end if;
         if not Scalar (V, Int_Kind) or else D.Nodes (V).Value.Negative then
            raise Ion_Tool_IO.IO_Error with "invalid protocol version";
         end if;
         Ion.Numbers.UInt
           (Slice
              (Buffer (1 .. Used),
               D.Nodes (V).Value.First,
               D.Nodes (V).Value.Length),
            Version,
            Status);
         if Status /= OK or Version /= 2 then
            raise Ion_Tool_IO.IO_Error with "unsupported protocol version";
         end if;
         if not Scalar (F (1, "command"), String_Kind)
           or not Scalar (In_Node, Struct_Kind)
           or not Scalar (Out_Node, Struct_Kind)
         then
            raise Ion_Tool_IO.IO_Error with "incomplete transport contract";
         end if;
         if (Signature.Input = 0 and Atom (F (In_Node, "mode")) /= "unused")
           or (Signature.Input /= 0
               and then (Atom (F (In_Node, "mode")) /= "stream"
                         or Atom (F (In_Node, "encoding")) /= "ion_binary_1_0"
                         or Atom (F (In_Node, "scheme")) /= "input"))
           or (Signature.Output = 0
               and Atom (F (Out_Node, "encoding")) /= "text_utf8")
           or (Signature.Output /= 0
               and then (Atom (F (Out_Node, "encoding")) /= "ion_binary_1_0"
                         or Atom (F (Out_Node, "scheme")) /= "output"))
         then
            raise Ion_Tool_IO.IO_Error
              with "scheme and transport descriptions disagree";
         end if;
      end Check_Envelope;
   begin
      Path := Locate_Exec_On_Path (Commands (Index).Args (1));
      if Path = null then
         raise Ion_Tool_IO.IO_Error
           with "cannot find command " & Commands (Index).Args (1);
      end if;
      Argv (1) := new String'("--type");
      for J in 2 .. Natural (Commands (Index).Args.Length) loop
         if not End_Options
           and then Commands (Index).Args (J) in "--help" | "--type" | "-h"
         then
            raise Ion_Tool_IO.IO_Error
              with
                "pipeline stages must describe normal execution, not introspection";
         end if;
         if Commands (Index).Args (J) = "--" then
            End_Options := True;
         end if;
         Argv (J) := new String'(Commands (Index).Args (J));
      end loop;
      Temp := Temp_File;
      if Temp = System.Null_Address then
         raise Ion_Tool_IO.IO_Error
           with "cannot create temporary contract capture";
      end if;
      FD := File_Descriptor (File_Number (Temp));
      Process := Non_Blocking_Spawn (Path.all, Argv, FD, Err_To_Out => False);
      if Process = Invalid_Pid then
         raise Ion_Tool_IO.IO_Error with "cannot query command type";
      end if;
      for Tick in 1 .. 500 loop
         Non_Blocking_Wait_Process (Finished, Success);
         exit when Finished = Process;
         if File_Length (FD) > Buffer'Length then
            raise Ion_Tool_IO.IO_Error
              with "RESOURCE_LIMIT: contract exceeds 1 MiB";
         end if;
         delay 0.01;
      end loop;
      if Finished /= Process then
         raise Ion_Tool_IO.IO_Error
           with "RESOURCE_LIMIT: type discovery exceeded 5 seconds";
      end if;
      Process := Invalid_Pid;
      if not Success then
         raise Ion_Tool_IO.IO_Error with "type discovery failed";
      end if;
      if File_Length (FD) > Buffer'Length then
         raise Ion_Tool_IO.IO_Error
           with "RESOURCE_LIMIT: contract exceeds 1 MiB";
      end if;
      Lseek (FD, 0, Seek_Set);
      Ion_Tool_IO.Read_Value (FD, Buffer.all, R, D.all, Used, EOF, St);
      if St /= OK or EOF then
         raise Ion_Tool_IO.IO_Error with "invalid type discovery document";
      end if;
      Node := Documents.Field (D.all, R.Symbol_Table, 1, "scheme");
      if Node = 0 then
         raise Ion_Tool_IO.IO_Error
           with
             "command has no quantified type scheme (requires command_type_v2)";
      end if;
      Stream_Types.Wire.Decode
        (Buffer (1 .. Used), D.all, R.Symbol_Table, Node, A, Signature, St);
      if St /= OK then
         raise Ion_Tool_IO.IO_Error
           with Status_Type'Image (St) & ": " & Stream_Types.Image (A.Error);
      end if;
      Check_Envelope;
      Ion_Tool_IO.Read_Value (FD, Buffer.all, R, D.all, Used, EOF, St);
      if St /= OK or not EOF then
         raise Ion_Tool_IO.IO_Error with "expected exactly one type contract";
      end if;
      Ignored := Close_File (Temp);
      Temp := System.Null_Address;
      for Arg of Argv loop
         Free (Arg);
      end loop;
      Free (Path);
   exception
      when others =>
         if Process /= Invalid_Pid then
            Kill_Process_Tree (Process);
            Wait_Process (Finished, Success);
         end if;
         if Temp /= System.Null_Address then
            Ignored := Close_File (Temp);
         end if;
         raise;
   end Query;
   function Quote (S : String) return String is
      R : Unbounded_String := To_Unbounded_String ("'");
   begin
      for C of S loop
         if C = ''' then
            Append (R, "'" & '"' & "'" & '"' & "'");
         else
            Append (R, C);
         end if;
      end loop;
      Append (R, "'");
      return To_String (R);
   end Quote;
   procedure Execute is
      Script : Unbounded_String;
      Shell  : GNAT.OS_Lib.String_Access := Locate_Exec_On_Path ("bash");
      Code   : Integer;
      Args   : Argument_List (1 .. 3);
   begin
      if Shell = null then
         raise Ion_Tool_IO.IO_Error with "--run requires bash";
      end if;
      for N in 1 .. Count loop
         if N > 1 then
            Append (Script, " | ");
         end if;
         for J in 1 .. Natural (Commands (N).Args.Length) loop
            if J > 1 then
               Append (Script, " ");
            end if;
            Append (Script, Quote (Commands (N).Args (J)));
         end loop;
      end loop;
      Args := [new String'("-o"), new String'("pipefail"), new String'("-c")];
      declare
         Full_Args : Argument_List (1 .. 4) :=
           [Args (1), Args (2), Args (3), new String'(To_String (Script))];
      begin
         Code := Spawn (Shell.all, Full_Args);
         for Arg of Full_Args loop
            Free (Arg);
         end loop;
      end;
      Free (Shell);
      Ada.Command_Line.Set_Exit_Status
        (if Code in 0 .. 255
         then Ada.Command_Line.Exit_Status (Code)
         else Ada.Command_Line.Failure);
   end Execute;
   Has_Commands         : Boolean := False;
   Int, Rec             : Stream_Types.Type_ID;
begin
   for J in 1 .. Ada.Command_Line.Argument_Count loop
      declare
         Arg : constant String := Ada.Command_Line.Argument (J);
      begin
         if not Has_Commands and Arg = "--run" then
            Run := True;
         elsif not Has_Commands and Arg in "--help" | "-h" then
            Help := True;
         elsif not Has_Commands and Arg = "--type" then
            Type_Info := True;
         elsif Arg = "::" then
            if Commands (Count).Args.Is_Empty or Count = Commands'Last then
               raise Ion_Tool_IO.IO_Error
                 with "empty stage or stage limit (32)";
            end if;
            Count := Count + 1;
         elsif not Has_Commands
           and then Arg'Length > 0
           and then Arg (Arg'First) = '-'
         then
            raise Ion_Tool_IO.IO_Error with "unknown checker option " & Arg;
         else
            Has_Commands := True;
            Commands (Count).Args.Append (Arg);
         end if;
      end;
   end loop;
   if Help and Type_Info then
      raise Ion_Tool_IO.IO_Error
        with "--help and --type are mutually exclusive";
   end if;
   if Help then
      Command_Protocol.Help (Info, Options, Examples, Buffer.all, Build, St);
   else
      if Has_Commands then
         for N in 1 .. Count loop
            if Commands (N).Args.Is_Empty then
               raise Ion_Tool_IO.IO_Error with "empty pipeline stage";
            end if;
            begin
               Query (N);
               if N = 1 then
                  Pipeline := Signature;
               else
                  if Signature.Input = 0 or Pipeline.Output = 0 then
                     raise Ion_Tool_IO.IO_Error
                       with
                         "non-stream connection (unused stdin or text stdout)";
                  end if;
                  Stream_Types.Unify
                    (A,
                     Signature.Input,
                     Pipeline.Output,
                     St,
                     Directional => True);
                  if St /= OK then
                     raise Ion_Tool_IO.IO_Error
                       with
                         Status_Type'Image (St)
                         & ": "
                         & Stream_Types.Image (A.Error);
                  end if;
                  Pipeline.Output := Signature.Output;
               end if;
            exception
               when E : Ion_Tool_IO.IO_Error =>
                  raise Ion_Tool_IO.IO_Error
                    with
                      "stage"
                      & Positive'Image (N)
                      & " ("
                      & Commands (N).Args (1)
                      & "): "
                      & Ada.Exceptions.Exception_Message (E);
            end;
         end loop;
      elsif Run or not Type_Info then
         raise Ion_Tool_IO.IO_Error
           with "expected pipeline stages; see --help";
      end if;
      if Run and not Type_Info then
         Execute;
         return;
      end if;
      if Type_Info then
         if Run then
            Signature := Pipeline;
         else
            Stream_Types.New_Type (A, Stream_Types.Int_Type, Int, St);
            Stream_Types.New_Type (A, Stream_Types.Record_Type, Rec, St);
            Stream_Types.Add_Field (A, Rec, "stages", Int, St);
            Stream_Types.New_Type (A, Stream_Types.Any_Type, Int, St);
            Stream_Types.Add_Field (A, Rec, "scheme", Int, St);
            Signature := (Input => 0, Output => Rec);
         end if;
         Begin_Typed_Contract
           ("ion-check",
            Signature.Input /= 0,
            False,
            Signature.Output /= 0,
            A,
            Signature,
            Buffer.all,
            Build,
            St);
         End_Contract (Buffer.all, Build, St);
      else
         Builders.Open
           (Buffer.all,
            Build,
            Struct_Kind,
            St,
            Annotation_1 => "pipeline_check_v1");
         Builders.Unsigned_Value
           (Buffer.all, Build, Word (Count), St, "stages");
         Stream_Types.Wire.Encode (A, Pipeline, Buffer.all, Build, St);
         Builders.Close (Buffer.all, Build, St);
      end if;
   end if;
   if St /= OK then
      raise Ion_Tool_IO.IO_Error with Status_Type'Image (St);
   end if;
   Ion_Tool_IO.Emit (Buffer (1 .. Build.Used), Build.Table);
exception
   when Ion_Tool_IO.Broken_Pipe =>
      null;
   when E : Ion_Tool_IO.IO_Error =>
      Ion_Tool_IO.Diagnostic
        ("ion-check", Ada.Exceptions.Exception_Message (E));
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
end Ion_Check;
