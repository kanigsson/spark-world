with Ada.Command_Line;
with Ada.Text_IO;
with Ion.Binary;

procedure Codec_Driver is
   use Ion;
   Hex     : constant String := "0123456789abcdef";
   function Decode (S : String) return String is
      R : String (1 .. S'Length / 2);
      function Digit (C : Character) return Natural
      is (if C in '0' .. '9'
          then Character'Pos (C) - 48
          else Character'Pos (C) - Character'Pos ('a') + 10);
   begin
      for J in R'Range loop
         R (J) :=
           Character'Val
             (Digit (S (S'First + 2 * (J - 1)))
              * 16
              + Digit (S (S'First + 2 * (J - 1) + 1)));
      end loop;
      return R;
   end Decode;
   Data    : constant String := Decode (Ada.Command_Line.Argument (3));
   Buffer  : String (1 .. 262_144) := [others => ' '];
   Used, N : Natural := 0;
   Status  : Status_Type := OK;
   Command : constant String := Ada.Command_Line.Argument (1);
   Flags   : constant String := Ada.Command_Line.Argument (2);
   A       : Annotation_Array := [1 => 4, others => 0];
begin
   if Command = "frame" then
      Binary.Encoded_Length (Data, N, Status);
      Ada.Text_IO.Put_Line (Status_Type'Image (Status) & Natural'Image (N));
      return;
   elsif Command = "annotate" then
      Binary.Annotate (A, 1, Data, Buffer, Used, Status);
   else
      Binary.Write
        (Kind'Value (Command),
         Data,
         Buffer,
         Used,
         Status,
         Is_Null  => Flags = "null",
         Negative => Flags = "negative",
         Bool     => Flags = "true");
   end if;
   Ada.Text_IO.Put_Line (Status_Type'Image (Status));
   if Status = OK then
      for J in 1 .. Used loop
         N := Character'Pos (Buffer (J));
         Ada.Text_IO.Put (Hex (1 + N / 16));
         Ada.Text_IO.Put (Hex (1 + N mod 16));
      end loop;
      Ada.Text_IO.New_Line;
   end if;
end Codec_Driver;
