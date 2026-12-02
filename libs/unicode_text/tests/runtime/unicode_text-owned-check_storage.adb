with System;
with Unicode_Text.Read_Owned;
with Test_Checks;
with Unicode_Text.Owned.Growing;

--  This test-only child can inspect the allocation without exposing an
--  address or a mutable alias in the public API.

procedure Unicode_Text.Owned.Check_Storage is
   use type System.Address;
   Buffer   : Buffer_Access := new String'(17 .. 20 => 'a');
   Original : constant System.Address := Buffer.all'Address;
   S        : Owned_String;

   type Observation is record
      Address : System.Address;
      Length  : Natural;
      First   : Positive;
   end record;

   function Observe (Bytes : String) return Observation
   is (Address => Bytes'Address, Length => Bytes'Length, First => Bytes'First);
   function Inspect is new Unicode_Text.Read_Owned (Observation, Observe);
begin
   Adopt (S, Buffer, 1);
   declare
      Seen : constant Observation := Inspect (S);
   begin
      Test_Checks.Check
        (Seen.Address = Original
         and then Seen.Length = 1
         and then Seen.First = 1,
         "query reads active bytes in original storage");
   end;
   Test_Checks.Check
     (S.Data.all'Address = Original, "adopt keeps the allocation");
   Append (S, Scalar_Value'(16#62#));
   Test_Checks.Check
     (S.Data.all'Address = Original, "fixed append stays in place");
   Growing.Reserve (S, 4);
   Growing.Append (S, "cd");
   Test_Checks.Check
     (S.Data.all'Address = Original, "no relocation while capacity suffices");
   Replace_Slice (S, 2, 3, "x");
   Test_Checks.Check
     (S.Data.all'Address = Original and then To_String (S) = "ax",
      "fixed edit keeps adopted storage");
   Clear (S);
   Test_Checks.Check
     (S.Data.all'Address = Original, "clear keeps the allocation");
   Growing.Reserve (S, 5);
   Test_Checks.Check
     (S.Data.all'Address /= Original, "growth replaces the allocation");
   Destroy (S);
end Unicode_Text.Owned.Check_Storage;
