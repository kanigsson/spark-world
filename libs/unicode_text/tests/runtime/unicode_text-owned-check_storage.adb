with System;
with Test_Checks;
with Unicode_Text.Owned.Growing;

--  This test-only child can inspect the allocation without exposing an
--  address or a mutable alias in the public API.

procedure Unicode_Text.Owned.Check_Storage is
   use type System.Address;
   Buffer   : Buffer_Access := new String'("a...");
   Original : constant System.Address := Buffer.all'Address;
   S        : Owned_String;
begin
   Adopt (S, Buffer, 1);
   Test_Checks.Check
     (S.Data.all'Address = Original, "adopt keeps the allocation");
   Append (S, Scalar_Value'(16#62#));
   Test_Checks.Check
     (S.Data.all'Address = Original, "fixed append stays in place");
   Growing.Reserve (S, 4);
   Growing.Append (S, "cd");
   Test_Checks.Check
     (S.Data.all'Address = Original, "no relocation while capacity suffices");
   Clear (S);
   Test_Checks.Check
     (S.Data.all'Address = Original, "clear keeps the allocation");
   Growing.Reserve (S, 5);
   Test_Checks.Check
     (S.Data.all'Address /= Original, "growth replaces the allocation");
   Destroy (S);
end Unicode_Text.Owned.Check_Storage;
