--  All variants see identical, pre-generated queries. For the integer
--  workloads, each even key occurs Copies times and odd keys are absent.
with Ada.Text_IO;  use Ada.Text_IO;
with Bench_Timing; use Bench_Timing;
with GNAT.Binary_Search;
with Interfaces;

procedure Bench_Search is
   package Search renames GNAT.Binary_Search;
   type Key is new Integer;
   type Table is array (Positive range <>) of Key;
   Data : Table (1 .. 262_144);
   function Read (I : Positive) return Key
   is (Data (I));
   function Less (I : Positive; K : Key) return Boolean
   is (Data (I) < K);
   function More (K : Key; I : Positive) return Boolean
   is (K < Data (I));
   function Low is new Search.Leftmost (Positive, Key, Less);
   function High is new Search.Rightmost (Positive, Key, More);
   function By_Key is new Search.Index (Positive, Key, Read, "<");

   subtype Count is Long_Long_Integer;
   procedure Report_Time
     (Name            : String;
      Calls           : Positive;
      Expected, Total : Count;
      Start           : Stopwatch)
   is
      Elapsed_Time : constant Duration := Elapsed (Start);
   begin
      if Total /= Expected then
         raise Program_Error with Name & " incorrect checksum" & Total'Image;
      end if;
      Put_Line (Name & Calls'Image & Total'Image & Elapsed_Time'Image);
   end Report_Time;

   type Pattern is (Random, Sequential, Hinted, Minimum);
   type Query is record
      Target : Key;
      Start  : Positive;
   end record;
   Batch   : constant := 32_768;
   Queries : array (1 .. Batch) of Query;
   use type Interfaces.Unsigned_32;
   Seed    : Interfaces.Unsigned_32 := 0;

   function Sample (N : Positive) return Natural is
   begin
      Seed := Seed * 1_664_525 + 1_013_904_223;
      return
        Natural
          (Interfaces.Shift_Right (Seed, 8) mod Interfaces.Unsigned_32 (N));
   end Sample;

   generic
      with
        function Bound
          (First, Last, Start : Positive; Element : Key) return Integer;
      Lower : Boolean;
   procedure Time
     (Name : String; N, Copies, Runs : Positive; Kind : Pattern := Random);

   procedure Time
     (Name : String; N, Copies, Runs : Positive; Kind : Pattern := Random)
   is
      Expected, Total : Count := 0;
      Timer           : Stopwatch;
   begin
      for I in 1 .. N loop
         Data (I) := Key (2 * ((I - 1) / Copies));
      end loop;
      for I in Queries'Range loop
         declare
            K   : constant Integer :=
              (case Kind is
                 when Random | Hinted => Sample (2 * (N / Copies)),
                 when Sequential      => (I - 1) mod (2 * (N / Copies)),
                 when Minimum         => -1);
            Pos : constant Natural :=
              (if Lower
               then 1 + (K + 1) / 2 * Copies
               else (K / 2 + 1) * Copies);
         begin
            Queries (I) :=
              (Key (K),
               (case Kind is
                  when Minimum => 1,
                  when Hinted  => Positive'Min (Pos, N),
                  when others  => 1 + (N - 1) / 2));
            Expected := Expected + Count (Pos);
         end;
      end loop;
      Timer := Started;
      for Pass in 1 .. Runs loop
         for Q of Queries loop
            Total := Total + Count (Bound (1, N, Q.Start, Q.Target));
         end loop;
      end loop;
      Report_Time (Name, Runs * Batch, Expected * Count (Runs), Total, Timer);
   end Time;
   procedure Left is new Time (Low, True);
   procedure Right is new Time (High, False);
   procedure Mapped is new Time (By_Key, True);

   procedure Words is
      --  Indefinite element type with a common prefix. The layout is
      --  deliberately unlike a direct comparison on machine integers.
      type Labels is array (1 .. 4_096) of String (1 .. 24);
      Names           : Labels;
      function Label (I : Positive) return String
      is (Names (I));
      function Find is new Search.Index (Positive, String, Label, "<");
      Runs            : constant := 4;
      Total, Expected : Count := 0;
      Keys            : array (1 .. Batch) of Positive;
      Timer           : Stopwatch;
   begin
      for I in Names'Range loop
         Names (I) :=
           "src/generated/unit_" & Integer'Image (10_000 + I) (2 .. 6);
      end loop;
      for I in Keys'Range loop
         Keys (I) := 1 + Sample (Names'Length);
         Expected := Expected + Count (Keys (I));
      end loop;
      Timer := Started;
      for Pass in 1 .. Runs loop
         for K of Keys loop
            Total := Total + Count (Find (1, Names'Last, 2_048, Names (K)));
         end loop;
      end loop;
      Report_Time ("names", Runs * Batch, Runs * Expected, Total, Timer);
   end Words;
begin
   Left ("singleton", 1, 1, 96);
   Left ("small", 16, 1, 32);
   Left ("medium", 1_024, 1, 12);
   Right ("right", 1_024, 1, 12);
   Mapped ("index", 1_024, 1, 12);
   Left ("duplicates", 1_024, 8, 12);
   Left ("sequential", 1_024, 1, 24, Sequential);
   Left ("hint", 1_024, 1, 16, Hinted);
   Left ("first", 1_024, 1, 256, Minimum);
   Left ("large", Data'Length, 1, 6);
   Words;
end Bench_Search;
