with Ore.Base64;
with Ore.Characters;
with Ore.Decimals; use Ore.Decimals;
with Ore.Images;
with Ore.Integers;
with Ore.Records;
with Test_Checks;  use Test_Checks;

procedure Text_Tests is
   procedure Test_Numbers is
      Slice : constant String (15 .. 18) := "017x";
      Last  : constant String := Ore.Images.Decimal (Natural'Last);
   begin
      Check (Read ("") = (Empty, 0));
      Check (Read ("000", 0) = (Ok, 0));
      Check (Read ("1", 0) = (Too_Large, 0));
      Check (Read ("9", 7) = (Too_Large, 0));
      Check (Read (Slice (15 .. 17), 17) = (Ok, 17));
      Check (Read (Slice, 16) = (Too_Large, 2));
      Check (Read (Slice, 17) = (Non_Digit, 3));
      Check (Read ("-1") = (Non_Digit, 0));
      Check (Read ("1 ") = (Non_Digit, 1));
      Check (Read (Last) = (Ok, Natural'Last));
      Check (Read (Last, Natural'Last - 1) = (Too_Large, Last'Length - 1));
      Check (Read (Last & '0') = (Too_Large, Last'Length));
      for N in 0 .. 1_000 loop
         Check (Read (Ore.Images.Decimal (N), N) = (Ok, N));
      end loop;
   end Test_Numbers;

   procedure Test_Signed is
      package S renames Ore.Integers;
      use type S.Read_Result;
      use type S.Read_Status;
      procedure Verify (N : S.Number; Base : S.Radix) is
         Text : constant String := S.Image (N, Base);
         Skip : constant Natural := Boolean'Pos (N < 0);
         Sign : constant String := (if N < 0 then "-" else "");
         B    : constant String := Base'Image;
      begin
         Check (S.Read (Text, Base) = (S.Ok, N));
         if Base <= 16 then
            Check
              (S.Number'Value
                 (Sign
                  & B (2 .. B'Last)
                  & "#"
                  & Text (Text'First + Skip .. Text'Last)
                  & "#")
               = N);
         end if;
      end Verify;
      Edge : constant String (Positive'Last - 2 .. Positive'Last) := "-42";
   begin
      Check (S.Read ("") = (S.Empty, 0));
      Check (S.Read ("+") = (S.Empty, 1));
      Check (S.Read (Edge) = (S.Ok, -42));
      Check (S.Read ("+003") = (S.Ok, 3));
      Check (S.Read ("-0") = (S.Ok, 0));
      Check (S.Read ("--1") = (S.Non_Digit, 1));
      Check (S.Read ("12x3") = (S.Non_Digit, 2));
      Check (S.Read ("9223372036854775808") = (S.Too_Large, 18));
      Check (S.Read ("-9223372036854775809") = (S.Too_Large, 19));
      Check (S.Image (S.Number'First) = "-9223372036854775808");
      Check (S.Image (S.Number'Last) = "9223372036854775807");
      Check (S.Read (S.Image (S.Number'First)) = (S.Ok, S.Number'First));
      Check (S.Read (S.Image (S.Number'Last)) = (S.Ok, S.Number'Last));
      for I in S.Number range -1000 .. 1000 loop
         declare
            Expected : constant String := I'Image;
         begin
            Check
              (S.Image (I)
               = Expected ((if I < 0 then 1 else 2) .. Expected'Last));
            Check (S.Read (S.Image (I)) = (S.Ok, I));
         end;
      end loop;
      Check (S.Image (-35, 36) = "-z");
      Check (S.Read ("+Zz", 36) = (S.Ok, 1295));
      Check (S.Read ("-DeAd", 16) = (S.Ok, -16#dead#));
      Check (S.Read ("102", 2) = (S.Non_Digit, 2));
      Check (S.Read ("0xff", 16) = (S.Non_Digit, 1));
      for Base in S.Radix loop
         Verify (S.Number'First, Base);
         Verify (S.Number'Last, Base);
         for I in S.Number range -65 .. 65 loop
            Verify (I, Base);
         end loop;
         Check
           (S.Read (S.Image (S.Number'First, Base) & "0", Base).Status
            = S.Too_Large);
         Check
           (S.Read (S.Image (S.Number'Last, Base) & "0", Base).Status
            = S.Too_Large);
      end loop;
   end Test_Signed;

   procedure Test_Base64 is
      use Ore.Base64;
      Slice : constant String (10 .. 12) := "foo";
   begin
      Check (Encode (Slice (10 .. 10)) = "Zg==");
      Check (Encode (Slice (10 .. 11)) = "Zm8=");
      Check (Encode (Slice) = "Zm9v");
      Check (Decode ("Zg==") = "f");
      Check (Decode ("Zm8=") = "fo");
      Check (Decode ("Zm9v", Final => False) = "foo");
      Check (Decode ("Zg==", Final => False) = "");
      Check (Decode ("Zm8=", Final => False) = "");
      Check (Decode ("Zh==") = ""); -- nonzero unused bits
      Check (Decode ("Zm9=") = "");
      Check (Decode ("Zg=A") = "");
      Check (Decode ("=AAA") = "");
      Check (Decode ("A=A=") = "");
      Check (Decode ("Zm-_") = "");
      Check (Decode ("Zm8 ") = "");
      for C in Character loop
         declare
            Raw : constant String := [C, Character'Last, ASCII.NUL];
         begin
            for Width in 1 .. 3 loop
               Check (Decode (Encode (Raw (1 .. Width))) = Raw (1 .. Width));
            end loop;
         end;
      end loop;
   end Test_Base64;

   procedure Test_Records is
      use Ore.Records;
      Edge : constant String (Positive'Last - 1 .. Positive'Last) := "xy";
      Data : String (1 .. 6);
      type Boundaries is array (Data'Range) of Natural;

      --  Store the inclusive end of each record, counting its delimiter.
      procedure Compare (Length, Cuts : Natural) is
         Expected, Actual : Boundaries := [others => 0];
         E, A             : Natural := 0;
         Start            : Positive := 1;
      begin
         for I in 1 .. Length loop
            if Data (I) = ASCII.NUL or else I = Length then
               E := E + 1;
               Expected (E) := I;
            end if;
         end loop;
         for Last in 1 .. Length loop
            if Last = Length or else (Cuts / 2**(Last - 1)) mod 2 = 1 then
               while Start <= Last loop
                  declare
                     Part : constant Fragment :=
                       Scan (Data (Start .. Last), ASCII.NUL);
                  begin
                     Start := Start + Part.Count;
                     if Part.Terminated then
                        A := A + 1;
                        Actual (A) := Start;
                        Check (Data (Start) = ASCII.NUL);
                        Start := Start + 1;
                     end if;
                  end;
               end loop;
            end if;
         end loop;
         if Length > 0 and then (A = 0 or else Actual (A) < Length) then
            A := A + 1;
            Actual (A) := Length;
            Check (Data (Length) /= ASCII.NUL);
         end if;
         Check (Expected = Actual);
      end Compare;
   begin
      Check (Combined_Length (5, (2, True), 7) = 7);
      Check (Combined_Length (5, (3, False), 7) = -1);
      Check (Combined_Length (Natural'Last, (1, False)) = -1);
      Check (Scan ("", ASCII.LF) = (0, False));
      Check (Scan (Edge, 'y') = (1, True));
      Check (Scan (Edge, ASCII.LF) = (2, False));
      Compare (0, 0);
      for Length in Data'Range loop
         for Bits in 0 .. 2**Length - 1 loop
            for I in 1 .. Length loop
               Data (I) :=
                 (if (Bits / 2**(I - 1)) mod 2 = 1 then 'x' else ASCII.NUL);
            end loop;
            for Cuts in 0 .. 2**(Length - 1) - 1 loop
               Compare (Length, Cuts);
            end loop;
         end loop;
      end loop;
   end Test_Records;
begin
   Start ("Ore text");
   declare
      use Ore.Characters;
      Alphabet : constant String := "0123456789abcdefghijklmnopqrstuvwxyz";
      Upper    : constant String := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ";
   begin
      for C in Character loop
         Check (Is_ASCII (C) = (Character'Pos (C) < 128));
         Check (Is_Printable (C) = (Is_ASCII (C) and not Is_Control (C)));
         Check (Is_Space (C) = (Character'Pos (C) in 9 .. 13 | 32));
         Check (Is_Letter (C) = (Value (C, 36) >= 10));
         Check (Is_Digit (C) = (Value (C) >= 0));
         Check (Is_Hex (C) = (Value (C, 16) >= 0));
         for B in Radix loop
            declare
               Expected : Code := -1;
            begin
               for I in 1 .. B loop
                  if C = Alphabet (I) or else C = Upper (I) then
                     Expected := I - 1;
                  end if;
               end loop;
               Check (Value (C, B) = Expected);
            end;
         end loop;
      end loop;
      for N in Digit_Code loop
         Check (Symbol (N) = Alphabet (N + 1));
         Check (Symbol (N, True) = Upper (N + 1));
      end loop;
   end;
   Test_Numbers;
   Test_Signed;
   Test_Base64;
   Test_Records;
   Report;
end Text_Tests;
