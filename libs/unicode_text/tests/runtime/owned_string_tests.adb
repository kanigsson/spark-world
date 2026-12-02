with Ada.Assertions;
with Test_Checks; use Test_Checks;
with Unicode_Text.Owned.Check_Storage;
with Unicode_Text.Owned.Growing;
with Unicode_Text.UTF_8;

procedure Owned_String_Tests is
   package Owned renames Unicode_Text.Owned;
   package Growing renames Owned.Growing;
   use type Owned.Buffer_Access;
   S, Copy : Owned.Owned_String;
   Four    : constant String := Unicode_Text.UTF_8.Encode_One (16#10_FFFF#);
   Shifted : constant String (17 .. 20) := Four;
   Buffer  : Owned.Buffer_Access;
begin
   Start ("owned_string_tests");
   Check
     (Owned.Is_Reclaimed (S) and then Owned.To_String (S) = "",
      "default empty owner");
   Growing.Reserve (S, 0);
   Owned.Append (S, "");
   Check (Owned.Is_Reclaimed (S), "zero reserve and empty append");
   Owned.Create (S, 4);
   Check
     (Owned.Capacity (S) = 4
      and then Owned.Byte_Length (S) = 0
      and then not Owned.Is_Reclaimed (S),
      "allocated empty owner");

   Owned.Append (S, Shifted);
   Check
     (Owned.To_String (S) = Four and then Owned.Capacity (S) = 4, "exact fit");
   begin
      Owned.Append (S, "x");
      Check (False, "fixed append rejects overflow");
   exception
      when Ada.Assertions.Assertion_Error =>
         Check
           (Owned.To_String (S) = Four,
            "fixed append rejects overflow before mutation");
   end;
   Growing.Append (S, Unicode_Text.Scalar_Value'(0));
   Check
     (Owned.Capacity (S) = 8
      and then Owned.To_String (S) = Four & Character'First,
      "geometric growth and embedded NUL");
   Growing.Reserve (S, 7);
   Check (Owned.Capacity (S) = 8, "reserve below capacity");
   Growing.Reserve (S, 17);
   Check
     (Owned.Capacity (S) = 17 and then Owned.Byte_Length (S) = 5,
      "explicit reserve retains text");
   Owned.Clone (S, Copy);
   Owned.Clear (S);
   Check
     (Owned.Capacity (S) = 17 and then Owned.To_String (S) = "",
      "clear retains capacity");
   Owned.Append (S, "different");
   Owned.Destroy (S);
   Check
     (Owned.Capacity (Copy) = 5
      and then Owned.To_String (Copy) = Four & Character'First,
      "clone owns independent storage");
   Owned.Destroy (Copy);
   Owned.Destroy (Copy);
   Check (Owned.Is_Reclaimed (Copy), "destroy is idempotent");

   --  Append at the largest possible Ada index; unused bytes need not be UTF-8.
   Buffer :=
     new String'(Positive'Last - 2 .. Positive'Last => Character'Val (255));
   Buffer (Buffer'First) := 'A';
   Owned.Adopt (S, Buffer, 1);
   Check
     (Buffer = null
      and then Owned.Capacity (S) = 3
      and then Owned.To_String (S) = "A",
      "adopt consumes shifted buffer and ignores spare bytes");
   Owned.Append (S, "BC");
   Check
     (Owned.To_String (S)'First = 1 and then Owned.To_String (S) = "ABC",
      "append up to Positive'Last and export normalized bounds");
   Owned.Append (S, "");
   Growing.Append (S, "defghijk");
   Check
     (Owned.Capacity (S) = 11 and then Owned.To_String (S) = "ABCdefghijk",
      "growth beyond doubled capacity");
   Owned.Destroy (S);

   Buffer := new String'("");
   Owned.Adopt (S, Buffer, 0);
   Check
     (Owned.Is_Reclaimed (S) and then Buffer = null,
      "reclaim zero-length allocation");
   Buffer := new String'(5 .. 7 => Character'Val (255));
   begin
      Owned.Adopt (S, Buffer, 1);
      Check (False, "adopt rejects malformed active bytes");
   exception
      when Ada.Assertions.Assertion_Error =>
         Check
           (Owned.Is_Reclaimed (S) and then Buffer /= null,
            "failed adopt retains ownership");
   end;
   Owned.Adopt (S, Buffer, 0);
   Check
     (not Owned.Is_Reclaimed (S) and then Owned.Byte_Length (S) = 0,
      "adopt empty active prefix");
   Owned.Clone (S, Copy);
   Check (Owned.Is_Reclaimed (Copy), "clone of empty text");
   Owned.Destroy (S);
   Growing.Append (S, Shifted);
   Check
     (Owned.To_String (S) = Four and then Owned.Capacity (S) = 4,
      "grow from reclaimed");
   Owned.Destroy (S);
   Check
     (Growing.Capacity_For (Natural'Last / 2 + 1, Natural'Last / 2 + 2)
      = Natural'Last,
      "doubling saturates without arithmetic overflow");
   Owned.Replace_Slice (S, 1, 0, "");
   Check (Owned.Is_Reclaimed (S), "empty fixed edit needs no storage");
   Growing.Replace_Slice (S, 1, 0, Four);
   Check
     (Owned.Capacity (S) = 4 and then Owned.To_String (S) = Four,
      "insert into reclaimed owner");
   Owned.Replace_Slice (S, 1, 1, "ab");
   Growing.Replace_Slice (S, 2, 0, Four);
   Check
     (Owned.Capacity (S) = 8 and then Owned.To_String (S) = "a" & Four & "b",
      "growing edit retains both sides after relocation");
   Growing.Replace_Slice (S, 1, 3, "");
   Check
     (Owned.Byte_Length (S) = 0 and then Owned.Capacity (S) = 8,
      "delete retains allocation");
   Owned.Destroy (S);
   Owned.Check_Storage;
   Report;
end Owned_String_Tests;
