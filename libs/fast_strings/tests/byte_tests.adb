with Fast_Strings.Maps; use Fast_Strings.Maps;
with Test_Checks;       use Test_Checks;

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
begin
   Start ("Byte operations");
   Test_Maps;
   Report;
end Byte_Tests;
