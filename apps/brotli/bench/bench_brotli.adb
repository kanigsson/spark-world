--  Benchmark: one-shot Brotli decompression with the library, in-process, so
--  that file I/O and the CLI's output-buffer retries are not in the time.
--
--  usage: bench_brotli INPUT OUT_CAP ITERS
--  prints: produced bytes, best wall time per iteration, MB/s of output

with Ada.Command_Line; use Ada.Command_Line;
with Ada.Streams;      use Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;      use Ada.Text_IO;

with Bench_Timing;
with Brotli; use Brotli;
with Brotli.Decoding;

procedure Bench_Brotli is
   type Byte_Array_Access is access Byte_Array;
   type Workspace_Access is access Brotli.Decoding.Workspace;

   function Load (Name : String) return Byte_Array_Access is
      use Ada.Streams.Stream_IO;
      F : Ada.Streams.Stream_IO.File_Type;
   begin
      Open (F, In_File, Name);
      declare
         Len  : constant Natural := Natural (Size (F));
         Buf  : constant Byte_Array_Access := new Byte_Array (1 .. Len);
         SEA  : Stream_Element_Array (1 .. Stream_Element_Offset (Len));
         Last : Stream_Element_Offset;
      begin
         Read (F, SEA, Last);
         for I in SEA'Range loop
            Buf (Natural (I)) := Byte (SEA (I));
         end loop;
         Close (F);
         return Buf;
      end;
   end Load;

   Input              : constant Byte_Array_Access := Load (Argument (1));
   Out_Cap            : constant Natural := Natural'Value (Argument (2));
   Iters              : constant Positive := Positive'Value (Argument (3));
   Output             : constant Byte_Array_Access :=
     new Byte_Array (1 .. Out_Cap);
   Work               : constant Workspace_Access :=
     new Brotli.Decoding.Workspace;
   Consumed, Produced : Natural := 0;
   Status             : Status_Type := OK;
   Watch              : Bench_Timing.Stopwatch;
   Best               : Duration := Duration'Last;
   Lap                : Duration;
begin
   for I in 1 .. Iters loop
      Watch := Bench_Timing.Started;
      Brotli.Decoding.Decompress
        (Input.all, Output.all, Work.all, Consumed, Produced, Status);
      Lap := Bench_Timing.Elapsed (Watch);
      if Status /= OK then
         Put_Line ("error: " & Status'Image);
         Set_Exit_Status (1);
         return;
      end if;
      Best := Duration'Min (Best, Lap);
   end loop;
   Put_Line
     (Natural'Image (Produced)
      & Duration'Image (Best)
      & Long_Float'Image
          (Long_Float (Produced)
           / 1.0E6
           / Long_Float'Max (Long_Float (Best), 1.0E-9)));
end Bench_Brotli;
