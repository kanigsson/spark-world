with Stream_Types;
with Ada.Command_Line;
with Ada.Exceptions;
with Ada.Text_IO;
with GNAT.OS_Lib;
with Ion.Binary;
with Display_Rendering;
with Ion.Builders;
with Ion.Symbols;
with Command_Protocol;
with Display_Description;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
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
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "ion-display: " & Message);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end Fail;

   Input_Name                                  : Unbounded_String;
   Has_Input                                   : Boolean := False;
   End_Options, Want_Help, Want_Type, Ion_Only : Boolean := False;

   procedure Type_Info is
      B, Table : String (1 .. 65_536) := [others => ' '];
      Build    : Ion.Builders.State;
      St       : Status_Type := OK;
      N        : Natural := 0;
      Types    : Stream_Types.Arena;
      Sig      : Stream_Types.Scheme;
   begin
      if not Has_Input or else To_String (Input_Name) = "-" then
         Stream_Types.New_Type (Types, Stream_Types.Any_Type, Sig.Input, St);
      end if;
      Command_Protocol.Begin_Typed_Contract
        ("ion-display",
         True,
         Has_Input and then To_String (Input_Name) /= "-",
         False,
         Types,
         Sig,
         B,
         Build,
         St);
      Command_Protocol.Stream_Type ("input", "$any", B, Build, St);
      Command_Protocol.End_Contract (B, Build, St);
      Ion.Symbols.Write_Table (Build.Table, Table, N, St);
      if St /= OK or Build.Depth /= 0 then
         raise Input_Error with "cannot encode type contract";
      end if;
      Send (Version_Marker & Table (1 .. N) & B (1 .. Build.Used));
   end Type_Info;

   procedure Help is
      use Command_Protocol;
      use Display_Description;
   begin
      Ada.Text_IO.Put_Line ("Usage: " & Image (Info.Usage));
      Ada.Text_IO.Put_Line (Image (Info.Summary));
      Ada.Text_IO.Put_Line (Image (Info.Argument_Summary));
      for Item of Options loop
         Ada.Text_IO.Put_Line
           ("  --"
            & Image (Item.Long_Name)
            & (if Item.Short_Name = Character'Val (0)
               then ""
               else ", -" & Item.Short_Name)
            & "  "
            & Image (Item.Summary));
      end loop;
   end Help;
begin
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
            Found := Command_Protocol.Find (Display_Description.Options, Arg);
            if Found = Display_Description.Help_Option then
               Want_Help := True;
            elsif Found = Display_Description.Ion_Option then
               Ion_Only := True;
            elsif Found = Display_Description.Type_Option then
               Want_Type := True;
            else
               Fail ("unknown option; see --help");
               return;
            end if;
         elsif Has_Input then
            Fail ("expected at most one input file; see --help");
            return;
         else
            Input_Name := To_Unbounded_String (Arg);
            Has_Input := True;
         end if;
      end;
   end loop;
   if Want_Help and Want_Type then
      Fail ("--help and --type are mutually exclusive");
      return;
   elsif Want_Help then
      Help;
      return;
   elsif Want_Type then
      Type_Info;
      return;
   elsif Has_Input and then To_String (Input_Name) /= "-" then
      FD := GNAT.OS_Lib.Open_Read (To_String (Input_Name), GNAT.OS_Lib.Binary);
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
      Reader.Next (Input (1 .. Used), P, E, Status);
      if Status = OK
        and then not Ion_Only
        and then Display_Rendering.Recognized (E, P.Symbol_Table)
      then
         declare
            Saved   : constant Reader.State := P;
            Root    : constant Binary.Event := E;
            Handled : Boolean;
         begin
            --  Validate the complete value, including every SID, before a
            --  specialized renderer may hide its wire representation.
            loop
               Reader.Next (Input (1 .. Used), P, E, Status);
               exit when Status /= OK;
            end loop;
            if Status /= End_Stream then
               raise Input_Error with Status_Type'Image (Status);
            end if;
            Display_Rendering.Render
              (Input (1 .. Used),
               Root,
               P.Symbol_Table,
               Output.all,
               Written,
               Handled,
               Status);
            if Status /= OK then
               raise Input_Error with Status_Type'Image (Status);
            end if;
            if Handled then
               Send (Output (1 .. Written));
               Status := End_Stream;
            else
               P := Saved;
               E := Root;
            end if;
         end;
      end if;
      while Status /= End_Stream loop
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
         Reader.Next (Input (1 .. Used), P, E, Status);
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
