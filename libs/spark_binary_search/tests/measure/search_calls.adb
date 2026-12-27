with GNAT.Binary_Search;

package body Search_Calls is
   type Key is new Integer;
   Data   : array (1 .. 262_144) of Key;
   Names  : array (1 .. 4_096) of String (1 .. 24);
   Result : Integer;
   function Read (I : Positive) return Key
   is (Data (I));
   function Less (I : Positive; K : Key) return Boolean
   is (Data (I) < K);
   function More (K : Key; I : Positive) return Boolean
   is (K < Data (I));
   function Name (I : Positive) return String
   is (Names (I));
   function Low is new GNAT.Binary_Search.Leftmost (Positive, Key, Less);
   function High is new GNAT.Binary_Search.Rightmost (Positive, Key, More);
   function Find is new GNAT.Binary_Search.Index (Positive, Key, Read, "<");
   function Label is new
     GNAT.Binary_Search.Index (Positive, String, Name, "<");

   procedure Initialize is
   begin
      for I in Data'Range loop
         Data (I) := Key (2 * I);
      end loop;
      for I in Names'Range loop
         Names (I) :=
           "src/generated/unit_" & Integer'Image (10_000 + I) (2 .. 6);
      end loop;
   end Initialize;
   procedure Empty is
   begin
      Result := 0;
   end Empty;
   procedure Small is
   begin
      Result := Low (1, 16, 8, 19);
   end Small;
   procedure Large is
   begin
      Result := Low (1, Data'Last, Data'Last / 2, 500_000);
   end Large;
   procedure Right is
   begin
      Result := High (1, 1_024, 512, 353);
   end Right;
   procedure Mapped is
   begin
      Result := Find (1, 1_024, 512, 353);
   end Mapped;
   procedure Words is
   begin
      Result := Label (1, Names'Last, Names'Last / 2, Names (3_141));
   end Words;
   function Hits return Natural
   is (Result);
end Search_Calls;
