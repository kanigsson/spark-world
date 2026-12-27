with Interfaces;
with GNAT.Binary_Search;

procedure Verify_Search with SPARK_Mode, Always_Terminates is
   type Place is (A, B, C);
   function Get (I : Place) return Natural
   is (Place'Pos (I));
   function Less (I : Place; K : Natural) return Boolean
   is (Get (I) < K);
   function Greater (K : Natural; I : Place) return Boolean
   is (K < Get (I));
   function L is new GNAT.Binary_Search.Leftmost (Place, Natural, Less);
   function R is new GNAT.Binary_Search.Rightmost (Place, Natural, Greater);
   function S is new GNAT.Binary_Search.Index (Place, Natural, Get, "<");
   function T is new
     GNAT.Binary_Search.Index (Place, Natural, Get, "<", False);
   generic
      type T is (<>);
   package Inst is
      function L is new GNAT.Binary_Search.Leftmost (T, T, "<");
      function R is new GNAT.Binary_Search.Rightmost (T, T, "<");
   end Inst;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type Interfaces.Unsigned_128;
   package Signed is new Inst (Integer);
   package Signed_64 is new Inst (Long_Long_Integer);
   package Signed_128 is new Inst (Long_Long_Long_Integer);
   package Modular is new Inst (Interfaces.Unsigned_32);
   package Modular_64 is new Inst (Interfaces.Unsigned_64);
   package Modular_128 is new Inst (Interfaces.Unsigned_128);
   type Letters is ('x', 'y', 'z');
   for Letters use ('x' => 7, 'y' => 40, 'z' => 201);
   package Nonlinear is new Inst (Letters);
   type Residue is mod 7;
   package Nonbinary is new Inst (Residue);
   function Name (I : Place) return String
   is (case I is
         when A => "",
         when B => "abc",
         when C => "abcde");
   function Lookup is new GNAT.Binary_Search.Index (Place, String, Name, "<");
   subtype Small is Integer range -10 .. 10;
   package Narrow is new Inst (Small);
   --  Verify a caller-supplied table and a dynamic direction. The only
   --  ordering required here is within the selected subrange.
   subtype Row is Integer range -20 .. 100;
   type Values is array (Row) of Integer;

   function Search
     (Data : Values; First, Last, Start : Row; Key : Integer; Lower : Boolean)
      return Integer
   with
     Pre  =>
       (Static =>
          Start in First .. Last
          and then (for all I in First .. Last =>
                      (for all J in I .. Last => Data (I) <= Data (J)))),
     Post =>
       (Static =>
          (for all I in First .. Last =>
             (if Lower
              then (Data (I) < Key) = (I < Search'Result)
              else (Data (I) > Key) = (I > Search'Result))))
   is
      function Read (I : Row) return Integer
      is (Data (I));
      function Bound is new
        GNAT.Binary_Search.Index (Row, Integer, Read, "<", Lower);
   begin
      return Bound (First, Last, Start, Key);
   end Search;
begin
   pragma Assert (Search ([others => 7], 2, 9, 4, 7, False) >= 9);
   pragma Assert (L (A, C, B, 1) = B);
   pragma Assert (R (A, C, B, 1) = B);
   pragma Assert (S (A, C, B, 1) = B);
   pragma Assert (T (A, C, B, 1) = B);
   pragma Assert (Signed.L (Integer'First, Integer'Last, 0, 13) = 13);
   pragma
     Assert
       (Signed_64.R (Long_Long_Integer'First, Long_Long_Integer'Last, 0, -1)
          = -1);
   pragma
     Assert
       (Signed_128.L
          (Long_Long_Long_Integer'First, Long_Long_Long_Integer'Last, 0, 42)
          = 42);
   pragma Assert (Modular.R (0, Interfaces.Unsigned_32'Last, 1, 0) = 0);
   pragma Assert (Modular_64.L (0, Interfaces.Unsigned_64'Last, 0, 1) = 1);
   pragma Assert (Modular_128.R (0, Interfaces.Unsigned_128'Last, 0, 1) = 1);
   pragma Assert (Nonlinear.L ('x', 'z', 'z', 'y') = 'y');
   pragma Assert (Nonbinary.R (0, 6, 6, 5) = 5);
   pragma Assert (Name (A) < "ab");
   pragma Assert (not (Name (B) < "ab"));
   pragma Assert (Lookup (A, C, C, "ab") = B);
   pragma Assert (Narrow.R (-10, 10, 0, -10) = -10);
end Verify_Search;
