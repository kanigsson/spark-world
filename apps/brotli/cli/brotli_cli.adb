--  Command-line front end for the Brotli decoder. File I/O and dynamic
--  allocation live here, outside the SPARK library.

with Ada.Command_Line; use Ada.Command_Line;
with Ada.Exceptions;   use Ada.Exceptions;
with Ada.Streams;      use Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Unchecked_Deallocation;

with Brotli; use Brotli;
with Brotli.Decoding;

procedure Brotli_CLI is

   type Byte_Array_Access is access Byte_Array;
   procedure Free is new
     Ada.Unchecked_Deallocation (Byte_Array, Byte_Array_Access);

   type Workspace_Access is access Brotli.Decoding.Workspace;
   procedure Free is new
     Ada.Unchecked_Deallocation (Brotli.Decoding.Workspace, Workspace_Access);

   --  File-sized buffers go on the heap: an automatic array of a few
   --  megabytes overflows the default process stack.
   Failure : exception;

   procedure Usage (File : File_Type := Standard_Output) is
   begin
      Put_Line (File, "Usage: brotli -d INPUT OUTPUT");
      Put_Line (File, "       brotli --help");
      New_Line (File);
      Put_Line (File, "Decompresses the Brotli stream in INPUT into OUTPUT.");
   end Usage;

   --  The files are read and written straight from the byte arrays the
   --  library works on, viewed as stream elements, rather than through a
   --  copy of each: at a few hundred megabytes a second, the copy costs as
   --  much as decoding does.
   pragma
     Compile_Time_Error
       (Stream_Element'Size /= Byte'Size,
        "a byte and a stream element must be the same size");

   function Load (Name : String) return Byte_Array_Access is
      use Ada.Streams.Stream_IO;
      F : Ada.Streams.Stream_IO.File_Type;
   begin
      Open (F, In_File, Name);
      if Size (F) > Ada.Streams.Stream_IO.Count (Buffer_Index'Last) then
         Close (F);
         raise Failure with "input file is too large";
      end if;
      declare
         Length : constant Natural := Natural (Size (F));
         Data   : constant Byte_Array_Access := new Byte_Array (1 .. Length);
         View   : Stream_Element_Array (1 .. Stream_Element_Offset (Length))
         with Import, Address => Data.all'Address;
         Last   : Stream_Element_Offset;
      begin
         if Length > 0 then
            Read (F, View, Last);
            if Last /= View'Last then
               raise Failure with "short read from " & Name;
            end if;
         end if;
         Close (F);
         return Data;
      end;
   end Load;

   procedure Save (Name : String; Data : Byte_Array) is
      use Ada.Streams.Stream_IO;
      F    : Ada.Streams.Stream_IO.File_Type;
      View : Stream_Element_Array (1 .. Stream_Element_Offset (Data'Length))
      with Import, Address => Data'Address;
   begin
      Create (F, Out_File, Name);
      Write (F, View);
      Close (F);
   end Save;

   procedure Decompress (Input_Name, Output_Name : String) is
      Input    : Byte_Array_Access := Load (Input_Name);
      Work     : Workspace_Access := new Brotli.Decoding.Workspace;
      Output   : Byte_Array_Access;
      --  A first guess of eight times the input covers most streams in one
      --  decode; a retry decodes again from the start. The guess is cheap
      --  even when it is far too large, because the array is not
      --  initialized and the system commits the pages of a large allocation
      --  only as they are written.
      Capacity : Natural :=
        Natural'Min
          (Buffer_Index'Last,
           Natural'Max
             (1_048_576,
              (if Input'Length > Natural'Last / 8
               then Natural'Last
               else 8 * Input'Length)));
      Consumed : Natural;
      Produced : Natural;
      Status   : Status_Type;
   begin
      --  The stream does not say how much it decodes to: grow the output
      --  until it fits, or until it cannot grow further.
      loop
         Output := new Byte_Array (1 .. Capacity);
         Brotli.Decoding.Decompress
           (Input.all, Output.all, Work.all, Consumed, Produced, Status);
         exit when
           Status /= Output_Too_Small or else Capacity = Buffer_Index'Last;
         Free (Output);
         --  Growing fourfold bounds the work retries waste by a third of
         --  the final decode.
         Capacity :=
           (if Capacity > Buffer_Index'Last / 4
            then Buffer_Index'Last
            else 4 * Capacity);
      end loop;

      if Status /= OK then
         raise Failure with "corrupt input: " & Status'Image;
      end if;
      if Consumed /= Input'Length then
         raise Failure with "corrupt input: data after the end of the stream";
      end if;
      Save (Output_Name, Output (1 .. Produced));
      Free (Output);
      Free (Work);
      Free (Input);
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
