with Ada.Command_Line; use Ada.Command_Line;
with Ada.Streams.Stream_IO;
with Roaring; use Roaring;
with Roaring.Portable; use Roaring.Portable;
with Test_Checks; use Test_Checks;

procedure Driver is
   package IO renames Ada.Streams.Stream_IO;
   use type Ada.Streams.Stream_Element_Offset;
   function Read (Path : String) return Bytes is
      F : IO.File_Type;
   begin
      IO.Open (F, IO.In_File, Path);
      declare
         Raw : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (IO.Size (F)));
         Last : Ada.Streams.Stream_Element_Offset;
      begin
         IO.Read (F, Raw, Last);
         IO.Close (F);
         if Last /= Raw'Last then
            raise Program_Error;
         end if;
         return D : Bytes (17 .. 16 + Address (Last)) do
            for I in Raw'Range loop
               D (16 + Address (I)) := Byte (Raw (I));
            end loop;
         end return;
      end;
   end Read;

   procedure Write (Path : String; D : Bytes) is
      F : IO.File_Type;
      Raw : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (D'Length));
   begin
      for I in Raw'Range loop
         Raw (I) := Ada.Streams.Stream_Element (D (D'First + Address (I) - 1));
      end loop;
      IO.Create (F, IO.Out_File, Path);
      IO.Write (F, Raw);
      IO.Close (F);
   end Write;

   A, B : Bitmap;
   OK : Boolean;
begin
   if Argument_Count = 0 then
      Start ("Roaring");
      for Runs in Boolean loop
         declare
            Name : constant String := (if Runs then "bitmapwithruns" else "bitmapwithoutruns");
         begin
            Decode (Read ("tests/data/" & Name & ".bin"), A, OK);
            Check (OK and then Cardinality (A) = 200_100, Name);
            for V in Value range 0 .. 800_000 loop
               if Contains (A, V) /= ((V < 100_000 and V mod 1000 = 0) or
                 (V in 300_000 .. 599_999 and V mod 3 = 0) or V in 700_000 .. 799_999)
               then
                  raise Program_Error with Name & V'Image;
               end if;
            end loop;
            Decode (Encode (A), B, OK);
            Check (OK and then Is_Empty (Combine (A, B, Symmetric_Difference)), "round trip");
         end;
      end loop;
      Set (A, Value'Last);
      Set (A, Value'Last);
      Check (Cardinality (A) = 200_101 and Contains (A, Value'Last));
      Set (A, Value'Last, False);
      Check (Cardinality (A) = 200_100 and not Contains (A, Value'Last));
      Decode ([0, 0], A, OK);
      Check (not OK and then Cardinality (A) = 200_100, "transactional error");
      Report;
   else
      Decode (Read (Argument (1)), A, OK);
      if not OK then
         Set_Exit_Status (Failure);
         return;
      end if;
      if Argument_Count = 4 then
         Decode (Read (Argument (3)), B, OK);
         if not OK then
            Set_Exit_Status (Failure);
            return;
         end if;
         A := Combine (A, B, Operation'Value (Argument (4)));
      end if;
      Write (Argument (2), Encode (A));
   end if;
end Driver;
