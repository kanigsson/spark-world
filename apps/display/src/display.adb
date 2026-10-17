with Ada.Command_Line;
with Ada.Exceptions;
with Ada.Text_IO;
with GNAT.OS_Lib;
with Ion.Binary;
with Ion.Buffers;
with Ion.Numbers;
with Ion.Reader;
with Ion.Text;

procedure Display is
   use Ion;
   use type GNAT.OS_Lib.File_Descriptor;
   Max_Value_Bytes         : constant := 16 * 1024 * 1024;
   Max_Text_Bytes          : constant := 1024 * 1024;
   type Buffer_Access is access String;
   Input                   : Buffer_Access;
   Output                  : Buffer_Access;
   FD                      : GNAT.OS_Lib.File_Descriptor :=
     GNAT.OS_Lib.Standin;
   Own_FD                  : Boolean := False;
   Broken_Pipe             : exception;
   Input_Error             : exception;
   P                       : Reader.State;
   R                       : Text.State;
   E                       : Binary.Event;
   Status                  : Status_Type := OK;
   Used, Required, Written : Natural;
   N                       : Integer;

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
               raise Input_Error with "cannot write stdout";
            end if;
         else
            Done := Done + Count;
         end if;
      end loop;
   end Send;

   procedure Fail (Message : String) is
   begin
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "display: " & Message);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end Fail;

   procedure Type_Info is
      --  The command signature is Ion; ISL constraints will accompany the
      --  shared command protocol in milestone 2. This already states the
      --  normal execution's accepted and emitted encodings unambiguously.
      B, Fields, Strings, Table, Wrapped : String (1 .. 4096) :=
        [others => ' '];
      U, F, S, T, W                      : Natural := 0;
      St                                 : Status_Type := OK;
      A                                  : Annotation_Array :=
        [1 => 3, others => 0];
   begin
      Binary.Write (String_Kind, "stdin", Strings, S, St);
      Binary.Write (String_Kind, "stdout", Strings, S, St);
      Numbers.Write_Var_UInt (7, Fields, F, St);
      Binary.Write (List_Kind, Strings (1 .. S), Fields, F, St);
      Binary.Write (Struct_Kind, Fields (1 .. F), Table, T, St);
      Binary.Annotate (A, 1, Table (1 .. T), Wrapped, W, St);
      Send (Version_Marker & Wrapped (1 .. W));
      F := 0;
      Numbers.Write_Var_UInt (10, Fields, F, St);
      Binary.Write
        (String_Kind,
         "Ion binary 1.0 stream, any supported Ion value",
         Fields,
         F,
         St);
      Numbers.Write_Var_UInt (11, Fields, F, St);
      Binary.Write
        (String_Kind, "text/plain; escaped, indented Ion text", Fields, F, St);
      Binary.Write (Struct_Kind, Fields (1 .. F), B, U, St);
      if St /= OK then
         raise Program_Error with "cannot encode type contract";
      end if;
      Send (B (1 .. U));
   end Type_Info;
begin
   if Ada.Command_Line.Argument_Count = 1
     and then Ada.Command_Line.Argument (1) = "--help"
   then
      Ada.Text_IO.Put_Line ("Usage: display [FILE|-]");
      Ada.Text_IO.Put_Line
        ("Render a binary Ion 1.0 stream as readable Ion text.");
      Ada.Text_IO.Put_Line
        ("Without FILE, read stdin. Text Ion input is not supported yet.");
      Ada.Text_IO.Put_Line
        ("--help  Show this help.  --type  Emit the command contract in Ion.");
      return;
   elsif Ada.Command_Line.Argument_Count = 1
     and then Ada.Command_Line.Argument (1) = "--type"
   then
      Type_Info;
      return;
   elsif Ada.Command_Line.Argument_Count > 1 then
      Fail ("expected at most one input file; see --help");
      return;
   elsif Ada.Command_Line.Argument_Count = 1
     and then Ada.Command_Line.Argument (1) /= "-"
   then
      if Ada.Command_Line.Argument (1)'Length > 0
        and then Ada.Command_Line.Argument (1) (1) = '-'
      then
         Fail ("unknown option; see --help");
         return;
      end if;
      FD :=
        GNAT.OS_Lib.Open_Read
          (Ada.Command_Line.Argument (1), GNAT.OS_Lib.Binary);
      if FD = GNAT.OS_Lib.Invalid_FD then
         Fail ("cannot open input file");
         return;
      end if;
      Own_FD := True;
   end if;
   Input := new String (1 .. Max_Value_Bytes);
   Output := new String (1 .. Max_Text_Bytes);
   loop
      Used := 0;
      Required := 1;
      loop
         N :=
           GNAT.OS_Lib.Read
             (FD,
              Input (Used + 1)'Address,
              Natural'Min (65_536, Required - Used));
         if N < 0 then
            if GNAT.OS_Lib.Errno /= 4 then
               raise Input_Error with "cannot read input";
            end if;
         elsif N = 0 then
            if Used /= 0 then
               raise Input_Error with "truncated Ion value";
            end if;
            exit;
         else
            Used := Used + N;
            Binary.Encoded_Length (Input (1 .. Used), Required, Status);
            if Status = Need_Input then
               Required := Used + 1;
            elsif Status /= OK then
               raise Input_Error with Status_Type'Image (Status);
            elsif Required > Max_Value_Bytes then
               raise Input_Error with "RESOURCE_LIMIT: value exceeds 16 MiB";
            elsif Used = Required then
               exit;
            end if;
         end if;
      end loop;
      exit when Used = 0;
      loop
         Reader.Next (Input (1 .. Used), P, E, Status);
         exit when Status = End_Stream;
         if Status /= OK then
            raise Input_Error with Status_Type'Image (Status);
         end if;
         Written := 0;
         Text.Write_Event
           (Input (1 .. Used),
            E,
            P.Symbol_Table,
            R,
            Output.all,
            Written,
            Status);
         if Status /= OK then
            raise Input_Error with Status_Type'Image (Status);
         end if;
         Send (Output (1 .. Written));
      end loop;
      if P.Position.Depth /= 0 then
         raise Input_Error with "truncated container";
      end if;
      Reader.Refill (P);
   end loop;
   if Own_FD then
      GNAT.OS_Lib.Close (FD);
   end if;
exception
   when Broken_Pipe =>
      if Own_FD then
         GNAT.OS_Lib.Close (FD);
      end if;
   when Ex : Input_Error =>
      if Own_FD then
         GNAT.OS_Lib.Close (FD);
      end if;
      Fail (Ada.Exceptions.Exception_Message (Ex));
end Display;
