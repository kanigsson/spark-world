with Ore.Decimals; use Ore.Decimals;
with Ore.Images;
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
begin
   Start ("Ore text");
   Test_Numbers;
   Report;
end Text_Tests;
