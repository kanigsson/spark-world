package Finite is
   type Color is (Red, Green, Blue);
   type Counter is mod 5;
   subtype Small is Integer range -2 .. 2;
   subtype Edge is Integer range Integer'Last - 1 .. Integer'Last;
   type Buffer is array (-1 .. 1) of Small;
   Data  : Buffer := (-1, 0, 1);
   X     : Small := 0;
   M     : Counter := 0;
   Ready : Boolean := True;
   procedure Change (I : Small; C : Color; N : Counter)
   with
     Pre  => Ready and then (I < -1 or else I > 1 or else Data (I) = I),
     Post => M = N + 1 and Ready /= Ready'Old;
   procedure Change (I : Small)
   with Pre => I /= 0;
   procedure Nested (I : Small);
   procedure Narrow (I : Small);
   procedure Fetch (I : Small);
   procedure Overflow (I : Edge);
   procedure Broken (I : Small)
   with Pre => Data (I) = 0;
   procedure Disabled
   with Pre => not Ready;
   procedure Stop
   with Pre => Ready;
   procedure Arithmetic (A : Small; B : Small; Kind : Small);
   procedure Illegal;
   function Bad_Initial return Small
   is (0)
   with Post => Bad_Initial'Result = 1;
   function Bad_Entry return Small
   is (0)
   with Pre => not Ready;
end Finite;
