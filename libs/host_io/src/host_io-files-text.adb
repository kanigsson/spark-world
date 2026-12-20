with Fast_Strings.Buffers; use Fast_Strings.Buffers;
with Ore.Records;          use Ore.Records;

package body Host_IO.Files.Text
  with SPARK_Mode
is
   procedure Discard (Input : in out Reader) is
   begin
      Input.Taken := 0;
      Input.Filled := 0;
   end Discard;

   --  Consume at most one fragment and leave all lookahead in the reader.
   procedure Take
     (Source   : String;
      Data     : in out String;
      Length   : in out Natural;
      Consumed : out Natural;
      Done     : out Boolean)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Length <= Data'Length
       and then Source'Length in 1 .. Data'Length - Length,
     Post   =>
       (Static =>
          Length in Length'Old .. Data'Length
          and then Consumed in 1 .. Source'Length
          and then Consumed = Length - Length'Old + Boolean'Pos (Done)
          and then (if Done
                    then Source (Source'First + (Consumed - 1)) = ASCII.LF)
          and then Slice (Data, Length'Old, Length - Length'Old)
                   = Slice (Source, 0, Length - Length'Old)
          and then (for all K in Data'Range =>
                      (if K - Data'First < Length'Old
                         or else K - Data'First >= Length
                       then Data (K) = Data'Old (K)
                       else Data (K) /= ASCII.LF)))
   is
      Item : constant Fragment := Scan (Source, ASCII.LF);
   begin
      Put (Data, Length, Slice (Source, 0, Item.Count));
      Length := Length + Item.Count;
      Done := Item.Terminated;
      Consumed := Item.Count + Boolean'Pos (Done);
   end Take;

   procedure Read_Line
     (FD     : Integer;
      Input  : in out Reader;
      Data   : in out String;
      Length : out Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       Data'Length > 0
       and then Input.Taken <= Input.Filled
       and then Input.Filled <= Input.Capacity,
     Post   =>
       (Static =>
          Input.Taken <= Input.Filled
          and then Input.Filled <= Input.Capacity
          and then Length <= Data'Length
          and then Result in Ok | End_Of_Input | IO_Error | No_Space
          and then (if Result = No_Space then Length = Data'Length)
          and then Fragment_Of_Line (Data'Old, Data, Length))
   is
      S    : Byte_IO.Read_Status;
      Used : Natural;
      Done : Boolean;
   begin
      Length := 0;
      loop
         pragma
           Loop_Invariant
             (Input.Taken <= Input.Filled
                and then Input.Filled <= Input.Capacity
                and then Length <= Data'Length);
         pragma
           Loop_Invariant
             (Static => Fragment_Of_Line (Data'Loop_Entry, Data, Length));
         pragma Loop_Variant (Increases => Length);
         if Input.Taken = Input.Filled then
            Input.Taken := 0;
            Input.Filled := 0;
            Byte_IO.Read_Some
              (FD, Input.Bytes, Input.Filled, Input.Capacity, S);
            Result := Decode (S);
            if Result /= Ok then
               return;
            end if;
         end if;
         if Length = Data'Length then
            if Input.Bytes (Input.Taken + 1) = ASCII.LF then
               Input.Taken := Input.Taken + 1;
               Result := Ok;
            else
               Result := No_Space;
            end if;
            return;
         end if;
         Take
           (Slice
              (Input.Bytes,
               Input.Taken,
               Natural'Min (Input.Filled - Input.Taken, Data'Length - Length)),
            Data,
            Length,
            Used,
            Done);
         Input.Taken := Input.Taken + Used;
         if Done then
            Result := Ok;
            return;
         end if;
      end loop;
   end Read_Line;

   procedure Get_Line
     (F      : File;
      Input  : in out Reader;
      Data   : in out String;
      Length : out Natural;
      Result : out Status) is
   begin
      Read_Line (Handles.Value (F.Handle), Input, Data, Length, Result);
   end Get_Line;

   procedure Get_Line
     (Input  : in out Reader;
      Data   : in out String;
      Length : out Natural;
      Result : out Status) is
   begin
      Read_Line (0, Input, Data, Length, Result);
   end Get_Line;

   procedure Emit (FD : Integer; Data : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   => Result in Ok | Broken_Pipe | IO_Error
   is
      S : Byte_IO.Write_Status;
   begin
      Byte_IO.Write_All (FD, Data, S);
      Result := Decode (S);
      if Result = Ok then
         Byte_IO.Write_All (FD, (1 => ASCII.LF), S);
         Result := Decode (S);
      end if;
   end Emit;

   procedure Put_Line (To : Channel; Data : String; Result : out Status) is
   begin
      Emit (1 + Channel'Pos (To), Data, Result);
   end Put_Line;

   procedure Put_Line (F : File; Data : String; Result : out Status) is
   begin
      Emit (Handles.Value (F.Handle), Data, Result);
   end Put_Line;
end Host_IO.Files.Text;
