--  Same file-driver interface as bwt_file, restricted to bijective encoding.
with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Streams.Stream_IO; use Ada.Streams.Stream_IO;
with Ada.Text_IO;
with Ada.Calendar;          use Ada.Calendar;
with BWT_Induced;

procedure Induced_File is
   type String_Access is access String;
   Input : String_Access;
   File  : File_Type;
   Best  : Duration := Duration'Last;
   Start : Time;
begin
   if Argument_Count /= 4 or else Argument (1) /= "be" then
      raise Constraint_Error
        with "usage: induced_file be INPUT OUTPUT REPETITIONS";
   end if;
   Open (File, In_File, Argument (2));
   Input := new String (1 .. Natural (Size (File)));
   String'Read (Stream (File), Input.all);
   Close (File);
   for Repeat in 1 .. Positive'Value (Argument (4)) loop
      Start := Clock;
      declare
         Encoded : constant String := BWT_Induced.Encode (Input.all);
      begin
         Best := Duration'Min (Best, Clock - Start);
         if Repeat = 1 then
            Create (File, Out_File, Argument (3));
            String'Write (Stream (File), Encoded);
            Close (File);
         end if;
      end;
   end loop;
   Ada.Text_IO.Put_Line (Duration'Image (Best));
end Induced_File;
