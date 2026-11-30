with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Ada.Streams.Stream_IO;
with BWT;
with BWT_Induced;

procedure Test_Induced is
   Contracts : constant Boolean :=
     Ada.Command_Line.Argument_Count > 0
     and then Ada.Command_Line.Argument (1) = "--contracts";
   Checked   : Natural := 0;
   procedure Check (S : String) is
      Actual   : constant String := BWT_Induced.Encode (S);
      Expected : constant String := BWT.Bijective_Encode (S);
   begin
      if Actual /= Expected then
         Put_Line ("Mismatch, length" & S'Length'Image);
         for C of S loop
            Put (Character'Pos (C)'Image);
         end loop;
         New_Line;
         raise Program_Error with "induced output differs";
      end if;
      if BWT.Bijective_Decode (Actual) /= S then
         raise Program_Error with "induced round trip";
      end if;
      Checked := Checked + 1;
   end Check;
   type Word is mod 2**32;
   Seed      : Word := 17;
begin
   Check ("");
   for N in 1 .. (if Contracts then 3 else 9) loop
      for Code in 0 .. 3**N - 1 loop
         declare
            S : String (1 .. N);
            V : Natural := Code;
         begin
            for I in S'Range loop
               S (I) :=
                 Character'Val
                   (case V mod 3 is
                      when 0      => 0,
                      when 1      => 128,
                      when others => 255);
               V := V / 3;
            end loop;
            Check (S);
         end;
      end loop;
   end loop;
   for N in 1 .. (if Contracts then 4 else 14) loop
      for Code in 0 .. 2**N - 1 loop
         declare
            S : String (1 .. N);
            V : Natural := Code;
         begin
            for I in S'Range loop
               S (I) := Character'Val (V mod 2);
               V := V / 2;
            end loop;
            Check (S);
         end;
      end loop;
   end loop;
   for Trial in 1 .. (if Contracts then 0 else 5_000) loop
      declare
         S : String (1 .. Trial mod 512);
      begin
         for I in S'Range loop
            Seed := Seed * 1_664_525 + 1_013_904_223;
            S (I) :=
              Character'Val ((Seed / 2**16) mod Word (1 + Trial mod 256));
         end loop;
         Check (S);
      end;
   end loop;
   if Contracts then
      --  Repeated LMS names, constant reduced factors and unequal factors.
      Put_Line ("Contracts: exhaustive cases passed; repeated LMS names");
      Flush;
      Check ("ababab");
      Put_Line ("Contracts: unequal LMS names");
      Flush;
      Check ("abacaba");
      Put_Line ("Contracts: unequal factors");
      Flush;
      Check ("banana");
   end if;
   if not Contracts then
      Check ("cbbcacbbcadacbadacba");
   end if;
   --  Optional large binary inputs exercise the same checked build used
   --  above. Lift the stack limit when passing multi-megabyte files.
   for Arg in (if Contracts then 2 else 1) .. Ada.Command_Line.Argument_Count
   loop
      declare
         package IO renames Ada.Streams.Stream_IO;
         File : IO.File_Type;
      begin
         IO.Open (File, IO.In_File, Ada.Command_Line.Argument (Arg));
         declare
            S : String (1 .. Natural (IO.Size (File)));
         begin
            String'Read (IO.Stream (File), S);
            IO.Close (File);
            Check (S);
         end;
      end;
   end loop;
   Put_Line ("Induced:" & Checked'Image & " encodings and round trips passed");
end Test_Induced;
