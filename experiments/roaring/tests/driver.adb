with SPARK.Big_Integers;
use type SPARK.Big_Integers.Big_Integer;
with Ada.Command_Line; use Ada.Command_Line;
with Ada.Streams.Stream_IO;
with Roaring;          use Roaring;
with Roaring.Reference;
with Roaring.Portable; use Roaring.Portable;
with Test_Checks;      use Test_Checks;

procedure Driver is
   package IO renames Ada.Streams.Stream_IO;
   use type Ada.Streams.Stream_Element_Offset;
   function Read (Path : String) return Bytes is
      F : IO.File_Type;
   begin
      IO.Open (F, IO.In_File, Path);
      declare
         Raw  :
           Ada.Streams.Stream_Element_Array
             (1 .. Ada.Streams.Stream_Element_Offset (IO.Size (F)));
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
      F   : IO.File_Type;
      Raw :
        Ada.Streams.Stream_Element_Array
          (1 .. Ada.Streams.Stream_Element_Offset (D'Length));
   begin
      for I in Raw'Range loop
         Raw (I) := Ada.Streams.Stream_Element (D (D'First + Address (I) - 1));
      end loop;
      IO.Create (F, IO.Out_File, Path);
      IO.Write (F, Raw);
      IO.Close (F);
   end Write;

   procedure Compare_Reference is
      Left, Right : Bitmap;
      L, R        : Sets.Set := Sets.Empty_Set;
      V           : Value;
   begin
      for I in 0 .. 191 loop
         V := Value ((I * 31) mod 97) * 65_537;
         Set (Left, V, I mod 3 /= 0);
         L := Reference.Updated (L, V, I mod 3 /= 0);
         if I mod 4 = 0 then
            Set (Right, V);
            R := Reference.Updated (R, V, True);
         end if;
      end loop;
      for Op in Operation loop
         declare
            Actual   : constant Bitmap := Combine (Left, Right, Op);
            Expected : constant Sets.Set := Reference.Combine (L, R, Op);
         begin
            for I in 0 .. 97 loop
               V := Value (I) * 65_537;
               Check (Contains (Actual, V) = Sets.Contains (Expected, V));
            end loop;
            Check
              (Big.To_Big_Integer (Cardinality (Actual))
               = Sets.Length (Expected));
         end;
      end loop;
   end Compare_Reference;

   procedure Check_Values (Raw : Bytes; B : in out Bitmap; Build : Boolean) is
   begin
      if Raw'Length mod 4 /= 0 then
         raise Program_Error with "truncated uint32 file";
      end if;
      for J in 0 .. Raw'Length / 4 - 1 loop
         declare
            P : constant Address := Raw'First + 4 * Address (J);
            V : Value := 0;
         begin
            for I in reverse 0 .. 3 loop
               V := V * 256 + Value (Raw (P + Address (I)));
            end loop;
            if Build then
               Set (B, V);
            elsif not Contains (B, V) then
               raise Program_Error with "missing value" & V'Image;
            end if;
         end;
      end loop;
      if Cardinality (B) /= Count (Raw'Length / 4) then
         raise Program_Error
           with "cardinality differs from distinct input count";
      end if;
   end Check_Values;

   A, B : Bitmap;
   OK   : Boolean;
begin
   if Argument_Count = 0 then
      Start ("Roaring");
      Compare_Reference;
      for Runs in Boolean loop
         declare
            Name : constant String :=
              (if Runs then "bitmapwithruns" else "bitmapwithoutruns");
         begin
            Decode (Read ("tests/data/" & Name & ".bin"), A, OK);
            Check (OK and then Cardinality (A) = 200_100, Name);
            for V in Value range 0 .. 800_000 loop
               if Contains (A, V)
                 /= ((V < 100_000 and V mod 1000 = 0)
                     or (V in 300_000 .. 599_999 and V mod 3 = 0)
                     or V in 700_000 .. 799_999)
               then
                  raise Program_Error with Name & V'Image;
               end if;
            end loop;
            Decode (Encode (A), B, OK);
            Check
              (OK and then Is_Empty (Combine (A, B, Symmetric_Difference)),
               "round trip");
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
   elsif Argument (1) = "--values" then
      Check_Values (Read (Argument (2)), A, Build => True);
      Write (Argument (3), Encode (A));
   elsif Argument (1) = "--members" then
      Decode (Read (Argument (2)), A, OK);
      if not OK then
         raise Program_Error with "reference bitmap rejected";
      end if;
      Check_Values (Read (Argument (3)), A, Build => False);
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
