--  Test the manual correspondence, including the choice of probes.
with Ada.Strings.Fixed;
with Ada.Text_IO; use Ada.Text_IO;
with GNAT.Binary_Search;

procedure Search_Traces is
   subtype Slot is Integer range -5 .. 5;
   function Image (I : Integer) return String
   is (Ada.Strings.Fixed.Trim (I'Image, Ada.Strings.Both));
   function Get (I : Slot) return Integer is
   begin
      Put (Image (I) & " ");
      return I;
   end Get;
   function Low is new GNAT.Binary_Search.Index (Slot, Integer, Get, "<");
   function High is new
     GNAT.Binary_Search.Index (Slot, Integer, Get, "<", False);
begin
   for A in Slot loop
      for B in A .. Slot'Last loop
         for Start in A .. B loop
            for K in A - 1 .. B + 1 loop
               Put_Line ("= " & Image (Low (A, B, Start, K)));
               Put_Line ("= " & Image (High (A, B, Start, K)));
            end loop;
         end loop;
      end loop;
   end loop;
end Search_Traces;
