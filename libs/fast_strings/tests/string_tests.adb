with Ada.Characters.Handling;
with Fast_Strings; use Fast_Strings;
with Test_Checks;  use Test_Checks;

procedure String_Tests is

   --------------
   -- Exercise --
   --------------

   procedure Exercise (S : String; Item, New_Item : Character) is
      First, Last, Matches           : Natural := 0;
      All_ASCII                      : Boolean := True;
      Replaced, Lower, Upper, Actual : String := S;
   begin
      for I in S'Range loop
         if S (I) = Item then
            if First = 0 then
               First := I;
            end if;
            Last := I;
            Matches := Matches + 1;
            Replaced (I) := New_Item;
         end if;
         if Character'Pos (S (I)) < 128 then
            Lower (I) := Ada.Characters.Handling.To_Lower (S (I));
            Upper (I) := Ada.Characters.Handling.To_Upper (S (I));
         else
            All_ASCII := False;
         end if;
      end loop;

      Check (Find (S, Item) = First, "first occurrence");
      Check (Reverse_Find (S, Item) = Last, "last occurrence");
      Check (Count (S, Item) = Matches, "count");
      Check (Is_ASCII (S) = All_ASCII, "ASCII classification");
      Replace (Actual, Item, New_Item);
      Check (Actual = Replaced, "replacement");
      Actual := S;
      To_Lower_ASCII (Actual);
      Check (Actual = Lower, "lowercase");
      Actual := S;
      To_Upper_ASCII (Actual);
      Check (Actual = Upper, "uppercase");
   end Exercise;

   Bytes  : String (17 .. 272);
   Buffer : String (1 .. 192);
   Edge   : constant String (Positive'Last - 64 .. Positive'Last) :=
     [Positive'Last => 'X', others => 'a'];
begin
   Start ("fast_strings", Stop_On_Fail => True);
   Exercise ("", 'x', 'y');
   Exercise ("aaaa", 'a', 'a');
   Exercise ("a" & ASCII.NUL & "aa", 'a', ASCII.NUL);
   Exercise (Edge, 'X', 'x');
   Exercise (Edge, 'a', 'b');
   Exercise (Edge, 'z', 'a');

   for C in Character loop
      Bytes (Bytes'First + Character'Pos (C)) := C;
   end loop;
   for C in Character loop
      Exercise (Bytes, C, ASCII.NUL);
   end loop;

   --  Vary alignment, length, and position across vector boundaries.
   --  Matching bytes immediately outside the slice must remain untouched.
   for Offset in 1 .. 32 loop
      for Length in 0 .. 97 loop
         declare
            First : constant Positive := Offset + 1;
            Last  : constant Positive := Offset + Length;
            Slice : String renames Buffer (First .. Last);
         begin
            Buffer := [others => Character'Last];
            Slice := [others => 'a'];
            Exercise (Slice, Character'Last, 'x');
            if Length > 0 then
               Slice (First + Offset mod Length) := Character'Last;
               Exercise (Slice, Character'Last, 'x');
            end if;
            Replace (Slice, Character'Last, 'a');
            Check
              (Buffer (First - 1) = Character'Last
               and then Buffer (Last + 1) = Character'Last
               and then (for all C of Slice => C = 'a'),
               "slice bounds");
         end;
      end loop;
   end loop;
   Report;
end String_Tests;
