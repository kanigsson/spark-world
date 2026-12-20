with Ada.Command_Line;
with Ada.Containers;
with Ada.Containers.Indefinite_Vectors;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Command_Protocol;
with Host_IO.Processes.Capture;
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

procedure Ion_Check is
   use Ion;
   package OS renames Host_IO.Processes;
   use type Host_IO.Status;
   use type OS.Outcome;
   use type OS.Child_State;
   use Command_Protocol;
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
   procedure Add (Args : in out OS.Vector; Value : String) is
      Result : Host_IO.Status;
   begin
      OS.Append (Args, Value, Result);
      if Result /= Host_IO.Ok then
         raise Ion_Tool_IO.IO_Error with "cannot encode command arguments";
      end if;
   end Add;

   procedure Query (Index : Positive) is
      function Query_Size return Natural is
         Size : Natural := 7;  --  --type and its terminator
      begin
         for J in 2 .. Natural (Commands (Index).Args.Length) loop
            Size := Size + Commands (Index).Args.Element (J)'Length + 1;
         end loop;
         return Size;
      end Query_Size;
      R           : Reader.State;
      Argv        : OS.Vector (Query_Size);
      Summary     : OS.Capture.Report;
      Empty       : String (1 .. 0);
      First       : Positive := 1;
      Last        : Natural := 0;
      Node        : Documents.Node_ID;
      procedure Read_Next is
         Size : Natural;
      begin
         St := End_Stream;
         while Last < Summary.Received loop
            First := Last + 1;
            Binary.Encoded_Length
              (Buffer (First .. Summary.Received), Size, St);
            if St /= OK or else Size not in 1 .. Summary.Received - Last then
               St := Invalid_Data;
               return;
            end if;
            Last := Last + Size;
            Ion_Tool_IO.Decode_Value (Buffer (First .. Last), R, D.all, St);
            exit when St /= End_Stream;
         end loop;
      end Read_Next;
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
              (Buffer (First .. Last),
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
              (Buffer (First .. Last),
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
      Add (Argv, "--type");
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
         Add (Argv, Commands (Index).Args (J));
      end loop;
      OS.Capture.Run
        (Commands (Index).Args (1),
         Argv,
         "",
         Buffer.all,
         Empty,
         5000,
         Summary,
         Inherit_Errors   => True,
         Stop_On_Overflow => True);
      if Summary.Output_Truncated then
         raise Ion_Tool_IO.IO_Error
           with "RESOURCE_LIMIT: contract exceeds 1 MiB";
      elsif Summary.Result = Host_IO.Timed_Out then
         raise Ion_Tool_IO.IO_Error
           with "RESOURCE_LIMIT: type discovery exceeded 5 seconds";
      elsif Summary.Result = Host_IO.Missing then
         raise Ion_Tool_IO.IO_Error
           with "cannot find command " & Commands (Index).Args (1);
      elsif Summary.Result /= Host_IO.Ok
        or else Summary.Finish /= (OS.Exited, 0)
      then
         raise Ion_Tool_IO.IO_Error with "type discovery failed";
      end if;
      Read_Next;
      if St /= OK then
         raise Ion_Tool_IO.IO_Error with "invalid type discovery document";
      end if;
      Node := Documents.Field (D.all, R.Symbol_Table, 1, "scheme");
      if Node = 0 then
         raise Ion_Tool_IO.IO_Error
           with
             "command has no quantified type scheme (requires command_type_v2)";
      end if;
      Stream_Types.Wire.Decode
        (Buffer (First .. Last),
         D.all,
         R.Symbol_Table,
         Node,
         A,
         Signature,
         St);
      if St /= OK then
         raise Ion_Tool_IO.IO_Error
           with Status_Type'Image (St) & ": " & Stream_Types.Image (A.Error);
      end if;
      Check_Envelope;
      Read_Next;
      if St /= End_Stream then
         raise Ion_Tool_IO.IO_Error with "expected exactly one type contract";
      end if;
      St := OK;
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
      Shell  : OS.Child;
      Result : Host_IO.Status;
      Finish : OS.Outcome;
   begin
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
      declare
         Args : OS.Vector (Length (Script) + 16);
      begin
         Add (Args, "-o");
         Add (Args, "pipefail");
         Add (Args, "-c");
         Add (Args, To_String (Script));
         OS.Spawn (Shell, "bash", Args, Result);
      end;
      if Result /= Host_IO.Ok then
         raise Ion_Tool_IO.IO_Error with "--run requires bash";
      end if;
      OS.Wait (Shell, Finish);
      Ada.Command_Line.Set_Exit_Status
        (if Finish.State = OS.Exited
         then Ada.Command_Line.Exit_Status (Finish.Code)
         else Ada.Command_Line.Failure);
   end Execute;
   Has_Commands : Boolean := False;
   Int, Rec     : Stream_Types.Type_ID;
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
