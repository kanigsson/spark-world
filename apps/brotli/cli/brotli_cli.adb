--  Bounded-buffer streaming front end; I/O and allocation stay outside SPARK.
with Ada.Command_Line; use Ada.Command_Line;
with Ada.Exceptions;   use Ada.Exceptions;
with Ada.Streams;      use Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;      use Ada.Text_IO;
with Brotli;           use Brotli;
with Brotli.Decoding;

procedure Brotli_CLI is
   Failure : exception;

   procedure Usage (File : File_Type := Standard_Output) is
   begin
      Put_Line (File, "Usage: brotli -d INPUT OUTPUT");
      Put_Line (File, "       brotli --help");
   end Usage;

   pragma
     Compile_Time_Error
       (Stream_Element'Size /= Byte'Size, "stream elements must be bytes");

   procedure Decompress (Input_Name, Output_Name : String) is
      use Ada.Streams.Stream_IO;
      Chunk                                 : constant := 65_536;
      --  A compressed header is transactional; even the format's largest
      --  possible tree groups and context maps fit in this bounded buffer.
      Max_Header                            : constant := 2**21;
      type Decoder_Access is access Brotli.Decoding.Decoder;
      type Buffer_Access is access Byte_Array;
      State                                 : constant Decoder_Access :=
        new Brotli.Decoding.Decoder;
      Input                                 : constant Buffer_Access :=
        new Byte_Array (1 .. Max_Header);
      Output                                : constant Buffer_Access :=
        new Byte_Array (1 .. Chunk);
      Source, Target                        : Ada.Streams.Stream_IO.File_Type;
      First, Used, Consumed, Produced, Want : Natural := 0;
      Status                                : Status_Type := Need_Input;
      Last                                  : Stream_Element_Offset;
      EOF                                   : Boolean := False;
   begin
      if Input_Name = Output_Name then
         raise Failure with "input and output must be different files";
      end if;
      Open (Source, In_File, Input_Name);
      Create (Target, Out_File, Output_Name);
      Brotli.Decoding.Reset (State.all);
      loop
         if Status = Need_Input then
            if EOF then
               raise Failure with "corrupt input: TRUNCATED_INPUT";
            end if;
            if Used = Max_Header then
               raise Failure with "corrupt input: header exceeds format bound";
            end if;
            --  Compact only for a refill, never for output-only pauses.
            Input (1 .. Used) := Input (First + 1 .. First + Used);
            First := 0;
            --  Geometric growth prevents quadratic header retries on a pipe
            --  or on tiny input fragments. Never buffer a metadata payload.
            Want := Natural'Min (Max_Header - Used, Natural'Max (Chunk, Used));
            declare
               View : Stream_Element_Array (1 .. Stream_Element_Offset (Want))
               with Import, Address => Input (Used + 1)'Address;
            begin
               Read (Source, View, Last);
            end;
            Used := Used + Natural (Last);
            EOF := End_Of_File (Source);
         end if;
         Brotli.Decoding.Process
           (State.all,
            Input (First + 1 .. First + Used),
            Output.all,
            Consumed,
            Produced,
            Status);
         if Produced > 0 then
            declare
               View :
                 Stream_Element_Array (1 .. Stream_Element_Offset (Produced))
               with Import, Address => Output.all'Address;
            begin
               Write (Target, View);
            end;
         end if;
         First := First + Consumed;
         Used := Used - Consumed;
         exit when Status = OK;
         if Status not in Need_Input | Need_Output then
            raise Failure with "corrupt input: " & Status'Image;
         end if;
      end loop;
      if Used /= 0 or else not EOF then
         raise Failure with "corrupt input: data after the end of the stream";
      end if;
      Close (Source);
      Close (Target);
   exception
      when others =>
         if Is_Open (Source) then
            Close (Source);
         end if;
         if Is_Open (Target) then
            Delete (Target);
         end if;
         raise;
   end Decompress;
begin
   if Argument_Count = 1
     and then (Argument (1) = "--help" or else Argument (1) = "-h")
   then
      Usage;
   elsif Argument_Count = 3 and then Argument (1) = "-d" then
      Decompress (Argument (2), Argument (3));
   else
      Usage (Standard_Error);
      Set_Exit_Status (2);
   end if;
exception
   when
     E :
       Failure
       | Ada.Streams.Stream_IO.Name_Error
       | Ada.Streams.Stream_IO.Use_Error
   =>
      Put_Line (Standard_Error, "brotli: " & Exception_Message (E));
      Set_Exit_Status (1);
end Brotli_CLI;
