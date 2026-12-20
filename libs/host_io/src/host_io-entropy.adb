package body Host_IO.Entropy
  with SPARK_Mode, Refined_State => (Source => OS.Pool)
is
   package OS
     with
       Abstract_State => (Pool with External => Async_Writers),
       Initializes    => null
   is
      procedure Sample
        (Data : in out String; Size : Positive; Count : out Natural)
      with
        Global            => (Input => Pool),
        Always_Terminates => False,
        Pre               => Size = Data'Length,
        Post              => Count <= Size;
   end OS;
   package body OS
     with SPARK_Mode => Off
   is
      procedure Sample
        (Data : in out String; Size : Positive; Count : out Natural)
      is
         procedure Read
           (Data : in out String; Size : Positive; Count : out Natural)
         with Import, Convention => C, External_Name => "host_entropy";
      begin
         Read (Data, Size, Count);
      end Sample;
   end OS;
   procedure Fill
     (Data : out String; Filled : out Natural; Result : out Status)
   is
      Count : Natural;
   begin
      Data := [others => ASCII.NUL];
      Filled := 0;
      Result := Ok;
      while Filled < Data'Length loop
         pragma Loop_Invariant (Filled < Data'Length and Result = Ok);
         pragma Loop_Variant (Increases => Filled);
         declare
            First : constant Positive := Data'First + Filled;
            Size  : constant Positive :=
              Natural'Min (4096, Data'Length - Filled);
         begin
            OS.Sample (Data (First .. First + (Size - 1)), Size, Count);
         end;
         if Count = 0 then
            Result := IO_Error;
            exit;
         end if;
         Filled := Filled + Count;
      end loop;
   end Fill;
end Host_IO.Entropy;
