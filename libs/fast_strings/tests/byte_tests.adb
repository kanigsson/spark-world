with Fast_Strings.Caseless; use Fast_Strings.Caseless;
with Fast_Strings.Maps;     use Fast_Strings.Maps;
with Test_Checks;           use Test_Checks;

procedure Byte_Tests is
   procedure Test_Maps is
      Edge      : String (Positive'Last - 2 .. Positive'Last) := "abc";
      All_Bytes : String (12 .. 267);
      Table     : Mapping := Identity;
   begin
      Check (Members ("") = Byte_Set'[others => False]);
      Check (Members ("aaba") = (Members ("a") or Members ("b")));
      Check (Find ("", Members ("x")) = 0);
      Check (Find (Edge, Members ("c")) = Positive'Last);
      Check (Find (Edge, Members ("ca")) = Edge'First);
      Check (Find (Edge, not Members ("abc")) = 0);
      Table ('a') := 'b';
      Table ('b') := 'a';
      Translate (Edge, Table);
      Check (Edge = "bac");
      for C in Character loop
         All_Bytes (12 + Character'Pos (C)) := C;
         Table (C) := Character'Val (255 - Character'Pos (C));
      end loop;
      Check (Members (All_Bytes) = Byte_Set'[others => True]);
      Translate (All_Bytes, Table);
      for C in Character loop
         Check (All_Bytes (All_Bytes'Last - Character'Pos (C)) = C);
      end loop;
   end Test_Maps;

   procedure Test_Caseless is
      Edge   : constant String (Positive'Last - 2 .. Positive'Last) := "ABC";
      Bytes  : String (12 .. 267);
      Mapped : String (Bytes'Range);

      procedure Compare_Reference (L, R : String) is
         A : String := L;
         B : String := R;
      begin
         Fast_Strings.To_Lower_ASCII (A);
         Fast_Strings.To_Lower_ASCII (B);
         Check (Equal (L, R) = (A = B));
         Check
           (Compare (L, R)
            = (if A = B then Same elsif A < B then Less else Greater));
         if A = B then
            Check (Hash (L) = Hash (R));
         end if;
      end Compare_Reference;
   begin
      Check (Hash ("") = 16#811C9DC5#);
      Check (Hash ("Hello") = 16#4F9F2CAB#);
      Compare_Reference ("", "");
      Compare_Reference (Edge, "abc");
      Compare_Reference (Edge, "ABD");
      Compare_Reference ("AB", Edge);
      Compare_Reference (Edge, "abc" & ASCII.NUL);
      Compare_Reference ("abc" & ASCII.NUL & "x", "ABC" & ASCII.NUL & "X");
      for C in Character loop
         Bytes (12 + Character'Pos (C)) := C;
         for D in Character loop
            Compare_Reference ([C], [D]);
         end loop;
      end loop;
      Mapped := Bytes;
      Translate (Mapped, Lower_Map);
      Fast_Strings.To_Lower_ASCII (Bytes);
      Check (Mapped = Bytes);
   end Test_Caseless;
begin
   Start ("Byte operations");
   Test_Maps;
   Test_Caseless;
   Report;
end Byte_Tests;
