--  bwt_file OP IN OUT REPS : OP in ce, cd, be, bd. Prints best wall time (s).
--  For ce, OUT gets 4-byte LE primary (1-based) followed by the column.
--  For cd, IN is that format.
with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Streams.Stream_IO; use Ada.Streams.Stream_IO;
with Ada.Text_IO;
with Ada.Calendar;          use Ada.Calendar;
with BWT;                   use BWT;

procedure Bwt_File is
   type SA is access String;
   function Read (Name : String) return SA is
      F : File_Type;
      R : SA;
   begin
      Open (F, In_File, Name);
      R := new String (1 .. Natural (Size (F)));
      String'Read (Stream (F), R.all);
      Close (F);
      return R;
   end Read;
   procedure Write (Name : String; Data : String; Prim : Integer := -1) is
      F : File_Type;
   begin
      Create (F, Out_File, Name);
      if Prim >= 0 then
         for K in 0 .. 3 loop
            Character'Write
              (Stream (F), Character'Val ((Prim / 256**K) mod 256));
         end loop;
      end if;
      String'Write (Stream (F), Data);
      Close (F);
   end Write;
   Op   : constant String := Argument (1);
   Inp  : constant SA := Read (Argument (2));
   Reps : constant Positive := Positive'Value (Argument (4));
   Best : Duration := Duration'Last;
   T0   : Time;
begin
   for R in 1 .. Reps loop
      T0 := Clock;
      if Op = "ce" then
         declare
            C : constant Classical_Result := Classical_Encode (Inp.all);
         begin
            Best := Duration'Min (Best, Clock - T0);
            if R = 1 then
               Write (Argument (3), C.Last, C.Primary);
            end if;
         end;
      elsif Op = "cd" then
         declare
            P : Natural := 0;
         begin
            for K in reverse 1 .. 4 loop
               P := P * 256 + Character'Pos (Inp (K));
            end loop;
            declare
               Col : constant String (1 .. Inp'Length - 4) :=
                 Inp (5 .. Inp'Last);
            begin
               T0 := Clock;
               declare
                  D : constant String := Classical_Decode (Col, P);
               begin
                  Best := Duration'Min (Best, Clock - T0);
                  if R = 1 then
                     Write (Argument (3), D);
                  end if;
               end;
            end;
         end;
      elsif Op = "be" then
         declare
            D : constant String := Bijective_Encode (Inp.all);
         begin
            Best := Duration'Min (Best, Clock - T0);
            if R = 1 then
               Write (Argument (3), D);
            end if;
         end;
      else
         declare
            D : constant String := Bijective_Decode (Inp.all);
         begin
            Best := Duration'Min (Best, Clock - T0);
            if R = 1 then
               Write (Argument (3), D);
            end if;
         end;
      end if;
   end loop;
   Ada.Text_IO.Put_Line (Duration'Image (Best));
end Bwt_File;
