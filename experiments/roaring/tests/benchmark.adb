with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;
with Bench_Timing; use Bench_Timing;
with Roaring; use Roaring;
with Roaring.Portable; use Roaring.Portable;
procedure Benchmark is
   N : constant Count := Count'Value (Argument (1));
   Step : constant Count := Count'Value (Argument (2));
   B, C : Bitmap;
   T : Stopwatch := Started;
   OK : Boolean;
begin
   for I in 0 .. N - 1 loop
      Set (B, Value ((Long_Long_Integer (I) * Long_Long_Integer (Step)) mod 2**32));
   end loop;
   Report ("construct", Elapsed (T));
   T := Started;
   declare
      D : constant Bytes := Encode (B);
   begin
      Report ("encode", Elapsed (T));
      T := Started;
      Decode (D, C, OK);
      Report ("decode", Elapsed (T));
      if not OK or else Cardinality (C) /= N then
         raise Program_Error;
      end if;
      Ada.Text_IO.Put_Line ("bytes" & D'Length'Image);
   end;
end Benchmark;
