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
        Post   =>
          (Static =>
             Count in -1 .. Data'Length
             and then (for all K in Data'Range =>
                         (if K - Data'First >= Count
                          then Data (K) = Data'Old (K))));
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

   procedure Read_Exact
     (FD     : Integer;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Natural;
      Status : out Read_Status) is
   begin
      Status := Progress;
      while Used < Target loop
         pragma Loop_Variant (Increases => Used);
         pragma
           Loop_Invariant
             (Used in Used'Loop_Entry .. Target and Status = Progress);
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Buffer'Range =>
                   (if K - Buffer'First < Used'Loop_Entry
                      or else K - Buffer'First >= Used
                    then Buffer (K) = Buffer'Loop_Entry (K))));
         Read_Some (FD, Buffer, Used, Target, Status);
         exit when Status /= Progress;
      end loop;
   end Read_Exact;

   procedure Write_Some
     (FD     : Integer;
      Data   : String;
      Sent   : out Natural;
      Status : out Write_Status)
   is
      Size  : constant Positive := Natural'Min (Block_Size, Data'Length);
      Count : Integer;
   begin
      OS.Write
        (FD, Data (Data'First .. Data'First + (Size - 1)), Count, Status);
      Sent := Count;
   end Write_Some;

   procedure Write_All
     (FD     : Integer;
      Data   : String;
      Sent   : out Natural;
      Status : out Write_Status)
   is
      Count : Natural;
   begin
      Sent := 0;
      Status := Complete;
      while Sent < Data'Length loop
         pragma Loop_Variant (Increases => Sent);
         pragma Loop_Invariant (Sent < Data'Length and Status = Complete);
         Write_Some (FD, Data (Data'First + Sent .. Data'Last), Count, Status);
         exit when Status /= Complete;
         Sent := Sent + Count;
      end loop;
   end Write_All;

   procedure Write_All (FD : Integer; Data : String; Status : out Write_Status)
   is
      Sent : Natural;
   begin
      Write_All (FD, Data, Sent, Status);
      pragma Assert ((Status = Complete) = (Sent = Data'Length));
   end Write_All;
end Byte_IO;
