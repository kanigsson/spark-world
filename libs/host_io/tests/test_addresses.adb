with Network_Addresses; use Network_Addresses;
with Ore.Decimals;
with Test_Checks;       use Test_Checks;

procedure Test_Addresses is
   use type Ore.Decimals.Read_Status;
   Top : constant String (Integer'Last - 2 .. Integer'Last) := "::1";
   procedure Valid (Text, Expected : String) is
      R : constant Parse_Result := Parse (Text);
   begin
      Check
        (R.Valid
         and then Image (R.Value) = Expected
         and then Parse (Image (R.Value)) = R,
         Text);
   end Valid;
   procedure Bad (Text : String) is
   begin
      Check (not Parse (Text).Valid, Text);
   end Bad;
   A   : constant Address := Parse ("192.0.2.128").Value;
   B   : constant Address := Parse ("192.0.2.255").Value;
begin
   Valid ("255.0.1.2", "255.0.1.2");
   Valid (Top, "0000:0000:0000:0000:0000:0000:0000:0001");
   Valid ("::", "0000:0000:0000:0000:0000:0000:0000:0000");
   Valid ("2001:DB8::ff00:42:8329", "2001:0db8:0000:0000:0000:ff00:0042:8329");
   Valid ("::ffff:192.0.2.128", "0000:0000:0000:0000:0000:ffff:c000:0280");
   Valid ("1:2:3:4:5:6:7::", "0001:0002:0003:0004:0005:0006:0007:0000");
   Bad ("");
   Bad ("01.2.3.4");
   Bad ("0.0.0.256");
   Bad ("1.2.3");
   Bad ("1.2.3.4.");
   Bad (":::");
   Bad ("1::2::3");
   Bad ("::ffff:1.2.3.4:1");
   Bad ("00000::");
   Bad ("1:2:3:4:5:6:7");
   Bad ("1:2:3:4:5:6:7::8");
   Bad ("::1%3");
   Check (Contains (A, 25, B) and then not Contains (A, 26, B));
   Check (Contains (A, 0, B) and then not Contains (A, 33, B));
   Check (not Contains (A, 0, Parse ("::").Value));
   Check (Contains (Parse ("::").Value, 127, Parse (Top).Value));
   Check (not Contains (Parse ("::").Value, 128, Parse (Top).Value));
   Check
     (Parse_Port ("65535").Value = 65535
      and then Parse_Port ("65536").Status = Ore.Decimals.Too_Large);
end Test_Addresses;
