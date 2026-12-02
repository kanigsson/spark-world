with Ada.Command_Line; use Ada.Command_Line;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Bench_Timing;     use Bench_Timing;
with Roaring;          use Roaring;
with Roaring.Portable; use Roaring.Portable;

procedure Benchmark is
   N    : constant Count := Count'Value (Argument (1));
   Step : constant Count := Count'Value (Argument (2));
   B    : Bitmap;
   T    : Stopwatch := Started;
   OK   : Boolean;
   function Item (I : Count) return Value
   is (Value ((Long_Long_Integer (I) * Long_Long_Integer (Step)) mod 2**32));
   procedure Memory (Field : String) is
      F : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, "/proc/self/status");
      while not Ada.Text_IO.End_Of_File (F) loop
         declare
            Line : constant String := Ada.Text_IO.Get_Line (F);
         begin
            if Ada.Strings.Fixed.Index (Line, Field & ":") = 1 then
               Ada.Text_IO.Put_Line (Line);
               exit;
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (F);
   end Memory;
begin
   for I in 0 .. N - 1 loop
      Set (B, Item (I));
   end loop;
   Report ("construct", Elapsed (T));
   Memory ("VmRSS");
   T := Started;
   declare
      D : constant Bytes := Encode (B);
      C : Bitmap;
   begin
      Report ("encode", Elapsed (T));
      T := Started;
      Decode (D, C, OK);
      Report ("decode", Elapsed (T));
      if not OK or else Cardinality (C) /= N then
         raise Program_Error;
      end if;
      Memory ("VmHWM");
      Ada.Text_IO.Put_Line ("bytes" & D'Length'Image);
   end;
   declare
      Other : Bitmap;
      Hits  : Count := 0;
   begin
      T := Started;
      for I in 0 .. N - 1 loop
         Hits := Hits + Boolean'Pos (Contains (B, Item (I)));
      end loop;
      Report ("lookup", Elapsed (T));
      if Hits /= N then
         raise Program_Error;
      end if;
      for I in N / 2 .. N / 2 + N - 1 loop
         Set (Other, Item (I));
      end loop;
      for Op in Operation loop
         T := Started;
         declare
            Result   : constant Bitmap := Combine (B, Other, Op);
            Expected : constant Count :=
              (case Op is
                 when Union                => N + N / 2,
                 when Symmetric_Difference => 2 * (N / 2),
                 when others               =>
                   (if Op = Difference then N / 2 else N - N / 2));
         begin
            Report (Op'Image, Elapsed (T));
            if Cardinality (Result) /= Expected then
               raise Program_Error;
            end if;
         end;
      end loop;
   end;
end Benchmark;
