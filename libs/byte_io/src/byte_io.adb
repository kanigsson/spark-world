with GNAT.OS_Lib;

package body Byte_IO
  with SPARK_Mode, Refined_State => (Streams => OS.Descriptors)
is
   Block_Size : constant := 65_536;

   package OS
     with Initializes => null, Abstract_State => (Descriptors with External)
   is
      procedure Read (FD : Integer; Data : in out String; Count : out Integer)
      with
        Global => (In_Out => Descriptors),
        Pre    => Data'Length > 0,
        Post   => Count in -1 .. Data'Length;
      procedure Write
        (FD     : Integer;
         Data   : String;
         Count  : out Integer;
         Status : out Write_Status)
      with
        Global => (In_Out => Descriptors),
        Pre    => Data'Length > 0,
        Post   =>
          (if Status = Complete then Count in 1 .. Data'Length else Count = 0);
   end OS;

   package body OS
     with SPARK_Mode => Off
   is
      use GNAT.OS_Lib;
      Interrupted : constant := 4;
      Pipe_Closed : constant := 32;

      procedure Read (FD : Integer; Data : in out String; Count : out Integer)
      is
      begin
         loop
            Count :=
              GNAT.OS_Lib.Read
                (File_Descriptor (FD), Data (Data'First)'Address, Data'Length);
            exit when Count >= 0 or else Errno /= Interrupted;
         end loop;
      end Read;

      procedure Write
        (FD     : Integer;
         Data   : String;
         Count  : out Integer;
         Status : out Write_Status) is
      begin
         loop
            Count :=
              GNAT.OS_Lib.Write
                (File_Descriptor (FD), Data (Data'First)'Address, Data'Length);
            if Count > 0 then
               Status := Complete;
               return;
            elsif Count = 0 or else Errno /= Interrupted then
               Status :=
                 (if Count < 0 and then Errno = Pipe_Closed
                  then Broken_Pipe
                  else Write_Error);
               Count := 0;
               return;
            end if;
         end loop;
      end Write;
   end OS;

   procedure Read_Some
     (FD     : Integer;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Positive;
      Status : out Read_Status)
   is
      Size  : constant Positive := Natural'Min (Block_Size, Target - Used);
      First : constant Positive := Buffer'First + Used;
      Count : Integer;
   begin
      OS.Read (FD, Buffer (First .. First + (Size - 1)), Count);
      if Count > 0 then
         Used := Used + Count;
         Status := Progress;
      else
         Status := (if Count = 0 then End_Of_Input else Read_Error);
      end if;
   end Read_Some;

   procedure Write_All (FD : Integer; Data : String; Status : out Write_Status)
   is
      Sent  : Natural := 0;
      Count : Integer;
   begin
      Status := Complete;
      while Sent < Data'Length loop
         pragma Loop_Variant (Increases => Sent);
         pragma Loop_Invariant (Sent < Data'Length and Status = Complete);
         declare
            First : constant Positive := Data'First + Sent;
            Size  : constant Positive :=
              Natural'Min (Block_Size, Data'Length - Sent);
         begin
            OS.Write (FD, Data (First .. First + (Size - 1)), Count, Status);
         end;
         exit when Status /= Complete;
         Sent := Sent + Count;
      end loop;
      pragma Assert (Status /= Complete or else Sent = Data'Length);
   end Write_All;
end Byte_IO;
