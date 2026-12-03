with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with Bench_Timing;     use Bench_Timing;
with Float_Text;       use Float_Text;
with Float_Text.Codec;
with Float_Text.Reference;

procedure Measure is
   use type Bits;
   --  Deterministic finite magnitudes spanning the exponent range.
   Count  : constant := 4096;
   subtype Slot is Positive range 1 .. Count;
   type Sample is record
      Raw  : Bits;
      Last : Natural;
      Text : String (1 .. 25);
   end record;
   Corpus : array (Slot) of Sample;
   P      : constant Precision := Precision'Value (Argument (1));
   Mode   : constant String := Argument (2);
   Runs   : constant Positive := Positive'Value (Argument (3));
   State  : Bits := 8173;
   Sum    : Bits := 0;
   Start  : Stopwatch;
   procedure Memory (Label : String) is
      Status : File_Type;
   begin
      Open (Status, In_File, "/proc/self/status");
      while not End_Of_File (Status) loop
         declare
            Line : constant String := Get_Line (Status);
         begin
            if Line'Length >= 6 and then Line (1 .. 6) = "VmHWM:" then
               Put_Line
                 (Label
                  & Natural'Image (Natural'Value (Line (8 .. Line'Last - 3))));
               exit;
            end if;
         end;
      end loop;
      Close (Status);
   end Memory;
   function Convert (Raw : Bits) return String
   is (if Mode = "ref-format"
       then Reference.Format (P, Raw)
       else Codec.Format (P, Raw));
begin
   if Mode = "startup" then
      return;
   end if;
   Memory ("initial-KiB");
   Start := Started;
   if Mode = "parse" or Mode = "ref-parse" then
      declare
         R : constant Parse_Result :=
           (if Mode = "parse"
            then Codec.Parse (P, "0.1")
            else Reference.Parse (P, "0.1"));
      begin
         Sum := R.Raw;
      end;
   else
      Sum := Bits (Convert (1)'Length);
   end if;
   Put_Line ("first-seconds " & Elapsed (Start)'Image);
   Start := Started;
   for Item of Corpus loop
      State := State * 6364136223846793005 + 1442695040888963407;
      Item.Raw := State mod Infinity (P);
      if Mode = "parse" or Mode = "ref-parse" then
         declare
            S : constant String := Codec.Format (P, Item.Raw);
         begin
            Item.Last := S'Length;
            Item.Text (1 .. S'Length) := S;
         end;
      end if;
   end loop;
   Put_Line ("corpus-seconds " & Elapsed (Start)'Image);
   Start := Started;
   for J in 1 .. Runs loop
      for Item of Corpus loop
         if Mode = "parse" or Mode = "ref-parse" then
            declare
               S : String renames Item.Text (1 .. Item.Last);
               R : constant Parse_Result :=
                 (if Mode = "parse"
                  then Codec.Parse (P, S)
                  else Reference.Parse (P, S));
            begin
               Sum := Sum + R.Raw;
            end;
         else
            Sum := Sum + Bits (Convert (Item.Raw)'Length);
         end if;
      end loop;
   end loop;
   Put_Line ("seconds " & Elapsed (Start)'Image);
   Put_Line ("calls " & Integer'Image (Count * Runs));
   Memory ("peak-KiB");
   Put_Line ("checksum " & Sum'Image);
end Measure;
