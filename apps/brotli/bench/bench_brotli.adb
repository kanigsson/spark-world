--  Benchmark library decoding in-process, excluding file I/O.
--
--  usage: bench_brotli INPUT OUT_CAP ITERS [stream]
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
   type Decoder_Access is access Brotli.Decoding.Decoder;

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
   Streaming          : constant Boolean :=
     Argument_Count = 4 and then Argument (4) = "stream";
   Output             : constant Byte_Array_Access :=
     new Byte_Array (1 .. (if Streaming then 65_536 else Out_Cap));
   Work               : constant Workspace_Access :=
     (if Streaming then null else new Brotli.Decoding.Workspace);
   State              : constant Decoder_Access :=
     (if Streaming then new Brotli.Decoding.Decoder else null);
   Consumed, Produced : Natural := 0;
   Status             : Status_Type := OK;
   Watch              : Bench_Timing.Stopwatch;
   Best               : Duration := Duration'Last;
   Lap                : Duration;
begin
   for I in 1 .. Iters loop
      Watch := Bench_Timing.Started;
      if Streaming then
         Brotli.Decoding.Reset (State.all);
         declare
            First, Available, C, P : Natural := 0;
         begin
            Produced := 0;
            Status := Need_Input;
            loop
               if Status = Need_Input then
                  if Available = Input'Length then
                     Status := Truncated_Input;
                     exit;
                  end if;
                  Available :=
                    Natural'Min
                      (Input'Length,
                       Available + Natural'Max (65_536, Available - First));
               end if;
               Brotli.Decoding.Process
                 (State.all,
                  Input (1 + First .. Available),
                  Output.all,
                  C,
                  P,
                  Status);
               First := First + C;
               Produced := Produced + P;
               exit when Status not in Need_Input | Need_Output;
            end loop;
            Consumed := First;
         end;
      else
         Brotli.Decoding.Decompress
           (Input.all, Output.all, Work.all, Consumed, Produced, Status);
      end if;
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
