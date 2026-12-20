package Host_IO.Files.Text
  with SPARK_Mode
is
   type Reader (Capacity : Positive) is limited private;
   function Buffered (Input : Reader) return Natural
   with Global => null;
   procedure Discard (Input : in out Reader)
   with Global => null, Post => Buffered (Input) = 0;

   --  Length counts payload bytes from Data'First. Outside the returned
   --  prefix, the caller's buffer is unchanged.
   function Fragment_Of_Line
     (Before, Data : String; Length : Natural) return Boolean
   is (Length <= Data'Length
       and then Data'First = Before'First
       and then Data'Last = Before'Last
       and then (for all K in Data'Range =>
                   (if K - Data'First < Length
                    then Data (K) /= ASCII.LF
                    else Data (K) = Before (K))))
   with Ghost => Static;

   --  Use one reader per stream. LF is consumed, all other bytes are data.
   --  No_Space means continue the same line. EOF can carry a final fragment.
   procedure Get_Line
     (F      : File;
      Input  : in out Reader;
      Data   : in out String;
      Length : out Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Readable (F) and then Data'Length > 0,
     Post   =>
       (Static =>
          Length <= Data'Length
          and then Result in Ok | End_Of_Input | IO_Error | No_Space
          and then (if Result = No_Space then Length = Data'Length)
          and then Fragment_Of_Line (Data'Old, Data, Length));

   --  Borrow standard input.
   procedure Get_Line
     (Input  : in out Reader;
      Data   : in out String;
      Length : out Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Data'Length > 0,
     Post   =>
       (Static =>
          Length <= Data'Length
          and then Result in Ok | End_Of_Input | IO_Error | No_Space
          and then (if Result = No_Space then Length = Data'Length)
          and then Fragment_Of_Line (Data'Old, Data, Length));

   type Channel is (Output, Error);
   procedure Put_Line (To : Channel; Data : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   => Result in Ok | Broken_Pipe | IO_Error;
   procedure Put_Line (F : File; Data : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Writable (F),
     Post   => Result in Ok | Broken_Pipe | IO_Error;
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   type Reader (Capacity : Positive) is limited record
      Bytes         : String (1 .. Capacity) := [others => ' '];
      Taken, Filled : Natural := 0;
   end record
   with
     Type_Invariant =>
       Reader.Taken <= Reader.Filled and then Reader.Filled <= Reader.Capacity;
   function Buffered (Input : Reader) return Natural
   is (Input.Filled - Input.Taken);
end Host_IO.Files.Text;
