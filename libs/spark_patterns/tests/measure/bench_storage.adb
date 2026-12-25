with Ada.Text_IO;     use Ada.Text_IO;
with Benchmark_Calls; use Benchmark_Calls;
with Interfaces.C;    use Interfaces.C;
with System.Secondary_Stack;

procedure Bench_Storage is
   type Callback is access procedure with Convention => C;
   function Stack_Probe (Run : Callback) return size_t
   with Import, Convention => C;
   function Probe_Heap_Calls return size_t
   with Import, Convention => C;
   function Probe_Heap_Requested return size_t
   with Import, Convention => C;
   function Probe_Heap_Peak return size_t
   with Import, Convention => C;
   function Probe_Heap_Outstanding return size_t
   with Import, Convention => C;
   function Probe_Secondary_Requests return size_t
   with Import, Convention => C;

   procedure Measure (Operation : String; Run : Callback) is
      Stack         : size_t := 0;
      Before, After : Long_Long_Integer := 0;
      Done          : Boolean := False;
   begin
      --  Start with an unused secondary stack. Wait for the task to
      --  finish and release its stack before counting retained blocks.
      declare
         task Worker;
         task body Worker is
         begin
            Before := System.Secondary_Stack.SS_Get_Max;
            Stack := Stack_Probe (Run);
            After := System.Secondary_Stack.SS_Get_Max;
            Done := True;
         end Worker;
      begin
         null;
      end;
      if not Done then
         raise Program_Error with "incomplete measurement";
      end if;
      Put_Line
        (Operation
         & Stack'Image
         & Before'Image
         & After'Image
         & Probe_Secondary_Requests'Image
         & Probe_Heap_Calls'Image
         & Probe_Heap_Requested'Image
         & Probe_Heap_Peak'Image
         & Probe_Heap_Outstanding'Image
         & Object_Bytes'Image
         & Hits'Image);
   end Measure;
begin
   Initialize;
   Measure ("install", Install'Access);
   Measure ("search", Search'Access);
   --  Same lifetime as a timed compilation, including finalization.
   Measure ("compile", Compile'Access);
end Bench_Storage;
