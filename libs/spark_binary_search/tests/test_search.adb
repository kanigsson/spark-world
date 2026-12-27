--  Compile this client unchanged against each implementation. Compare
--  with a linear scan. Counts include both directions of Index.
with Ada.Command_Line;
with Ada.Text_IO;        use Ada.Text_IO;
with GNAT.Binary_Search; use GNAT.Binary_Search;
with Interfaces;

procedure Test_Search is
   Checked, Wrong, Exceptions, Bad_Probes : Natural := 0;
   type Operation is (Low, High, Low_By_Key, High_By_Key);

   generic
      type T is (<>);
   procedure Grid;

   procedure Grid is
      type Item is range -1 .. 1;
      --  Separate the storage offsets used by the oracle from the
      --  discrete indices (possibly negative) exposed to the search.
      subtype Offset is Natural range 0 .. T'Pos (T'Last) - T'Pos (T'First);
      function Ord (I : T) return Offset
      is (T'Pos (I) - T'Pos (T'First));
      Data        : array (Offset) of Item;
      Seen        : array (Offset) of Boolean;
      Calls       : Natural;
      First_Probe : T := T'First;
      Left, Right : T;
      Invalid     : Boolean;

      function Read (I : T) return Item is
      begin
         if Calls = 0 then
            First_Probe := I;
         end if;
         Invalid :=
           Invalid or else I not in Left .. Right or else Seen (Ord (I));
         Seen (Ord (I)) := True;
         Calls := Calls + 1;
         return Data (Ord (I));
      end Read;

      function Less (I : T; K : Item) return Boolean
      is (Read (I) < K);
      function More (K : Item; I : T) return Boolean
      is (K < Read (I));
      function L is new Leftmost (T, Item, Less);
      function R is new Rightmost (T, Item, More);
      function LI is new Index (T, Item, Read, "<");
      function RI is new Index (T, Item, Read, "<", False);

      procedure Trial (Start : T; Op : Operation) is
         Lower  : constant Boolean := Op in Low | Low_By_Key;
         Expect : T'Base := (if Lower then Left else Right);
         Got    : T'Base;
         N      : Natural := 0;
         Limit  : Natural := 0;
      begin
         --  Keys are -1, 0 and 1. Count strict predecessors for the
         --  left cut, and strict successors for the right cut.
         for I in Left .. Right loop
            N := N + 1;
            if Lower and then Data (Ord (I)) < 0 then
               if Expect = T'Base'Last then
                  return;  --  no representable insertion point

               end if;
               Expect := T'Succ (Expect);
            elsif not Lower and then Data (Ord (I)) > 0 then
               if Expect = T'Base'First then
                  return;
               end if;
               Expect := T'Pred (Expect);
            end if;
         end loop;

         Checked := Checked + 1;
         Calls := 0;
         Invalid := False;
         Seen := [others => False];
         Got :=
           (case Op is
              when Low         => L (Left, Right, Start, 0),
              when High        => R (Left, Right, Start, 0),
              when Low_By_Key  => LI (Left, Right, Start, 0),
              when High_By_Key => RI (Left, Right, Start, 0));
         if Got /= Expect then
            Wrong := Wrong + 1;
         end if;
         --  With assertions enabled the GNAT precondition can itself
         --  probe one endpoint at a base-type limit.
         if N = 0 then
            Invalid := Calls /= 0;
         elsif (if Lower then Right < T'Base'Last else Left > T'Base'First)
         then
            Limit := 1;
            while N > 1 loop
               N := (N + 1) / 2;
               Limit := Limit + 1;
            end loop;
            Invalid :=
              Invalid
              or else Calls not in 1 .. Limit
              or else First_Probe /= Start;
         else
            return;
         end if;
         if Invalid then
            Bad_Probes := Bad_Probes + 1;
         end if;
      exception
         when Constraint_Error =>
            Exceptions := Exceptions + 1;
      end Trial;
   begin
      --  All ordered partitions of the array relative to the key,
      --  including duplicates, misses, full, singleton and null ranges.
      for P in 0 .. Data'Length loop
         for Q in P .. Data'Length loop
            for J in Offset loop
               Data (J) := (if J < P then -1 elsif J < Q then 0 else 1);
            end loop;
            for A in T loop
               Left := A;
               for B in T loop
                  Right := B;
                  for Start in T loop
                     if A > B or else Start in A .. B then
                        for Op in Operation loop
                           Trial (Start, Op);
                        end loop;
                     end if;
                  end loop;
               end loop;
            end loop;
         end loop;
      end loop;
   end Grid;

   --  Keep this separate from the grid. Some runtime versions recurse
   --  into a local wrapper when index and element types coincide.
   function Identity (I : Integer) return Integer;
   Calls_To_Get : Natural;
   No_Progress  : exception;
   function Identity (I : Integer) return Integer is
   begin
      Calls_To_Get := Calls_To_Get + 1;
      if Calls_To_Get > 10 then
         raise No_Progress;
      end if;
      return I;
   end Identity;
   function Same_Left is new Index (Integer, Integer, Identity, "<");
   function Same_Right is new Index (Integer, Integer, Identity, "<", False);

   type Letter is (A, B, C, D, E, F, G);
   for Letter use
     (A => 0, B => 3, C => 4, D => 20, E => 33, F => 46, G => 100);
   subtype Narrow is Integer range -3 .. 3;
   type Mod_7 is mod 7;
   type Mod_8 is mod 8;
   subtype Bottom is Integer range Integer'First .. Integer'First + 6;
   subtype Top is Integer range Integer'Last - 6 .. Integer'Last;
   procedure Enums is new Grid (Letter);
   procedure Small is new Grid (Narrow);
   procedure Odd is new Grid (Mod_7);
   procedure Even is new Grid (Mod_8);
   procedure Near_Min is new Grid (Bottom);
   procedure Near_Max is new Grid (Top);

   generic
      type T is (<>);
   procedure Extremes;

   procedure Extremes is
      function L is new Leftmost (T, T, "<");
      function R is new Rightmost (T, T, "<");
      type Samples is array (1 .. 4) of T;
      Values : constant Samples :=
        [T'First, T'Succ (T'First), T'Pred (T'Last), T'Last];
   begin
      for I of Values loop
         for K of Values loop
            for Lower in Boolean loop
               Checked := Checked + 1;
               begin
                  if (if Lower
                      then L (T'First, T'Last, I, K)
                      else R (T'First, T'Last, I, K))
                    /= K
                  then
                     Wrong := Wrong + 1;
                  end if;
               exception
                  when Constraint_Error =>
                     Exceptions := Exceptions + 1;
               end;
            end loop;
         end loop;
      end loop;
   end Extremes;
   --  For a widest signed range, (-1 + 0) / 2 rounds to 0 in Ada.
   --  A lower midpoint must be -1 to shrink the half-open interval.
   function Full_L is new
     Leftmost (Long_Long_Long_Integer, Long_Long_Long_Integer, "<");
   function Full_R is new
     Rightmost (Long_Long_Long_Integer, Long_Long_Long_Integer, "<");

   procedure Signed is new Extremes (Integer);
   procedure Signed_64 is new Extremes (Long_Long_Integer);
   procedure Signed_Wide is new Extremes (Long_Long_Long_Integer);
   procedure Modular is new Extremes (Interfaces.Unsigned_32);
   procedure Modular_64 is new Extremes (Interfaces.Unsigned_64);
   procedure Modular_Wide is new Extremes (Interfaces.Unsigned_128);
begin
   for Lower in Boolean loop
      Calls_To_Get := 0;
      Checked := Checked + 1;
      begin
         if (if Lower then Same_Left (1, 3, 2, 2) else Same_Right (1, 3, 2, 2))
           /= 2
         then
            Wrong := Wrong + 1;
         end if;
      exception
         when No_Progress =>
            Bad_Probes := Bad_Probes + 1;
      end;
   end loop;
   Enums;
   Small;
   Odd;
   Even;
   Near_Min;
   Near_Max;
   for K in Long_Long_Long_Integer range -5 .. 5 loop
      for Start in Long_Long_Long_Integer range -5 .. 5 loop
         for Lower in Boolean loop
            Checked := Checked + 1;
            if (if Lower
                then Full_L (-5, 5, Start, K)
                else Full_R (-5, 5, Start, K))
              /= K
            then
               Wrong := Wrong + 1;
            end if;
         end loop;
      end loop;
   end loop;
   Signed;
   Signed_64;
   Signed_Wide;
   Modular;
   Modular_64;
   Modular_Wide;
   Put_Line
     ("cases"
      & Checked'Image
      & " wrong"
      & Wrong'Image
      & " exceptions"
      & Exceptions'Image
      & " bad_probes"
      & Bad_Probes'Image);
   if Wrong + Exceptions + Bad_Probes /= 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Search;
