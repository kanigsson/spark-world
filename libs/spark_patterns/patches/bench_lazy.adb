with Ada.Real_Time; use Ada.Real_Time;
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Strings.Fixed; use Ada.Strings.Fixed;
with GNAT.Regpat; use GNAT.Regpat;

procedure Bench_Lazy is
   procedure Run
     (Tag, Pattern, Text : String; Expected : Boolean; N : Positive)
   is
      P     : constant Pattern_Matcher := Compile (Pattern);
      Start : Time;
      Hits  : Natural := 0;
   begin
      if Match (P, Text) /= Expected then
         raise Program_Error with Pattern;
      end if;
      Start := Clock;
      for I in 1 .. N loop
         if Match (P, Text) then
            Hits := Hits + 1;
         end if;
      end loop;
      declare
         Span : constant Duration := To_Duration (Clock - Start);
      begin
         if Hits /= (if Expected then N else 0) then
            raise Program_Error with Pattern;
         end if;
         Put_Line (Tag & N'Image & Hits'Image & Span'Image);
      end;
   end Run;
begin
   Run ("greedy", "^a*b$", 96 * 'a' & 'b', True, 400_000);
   Run ("class", "^a*?[b]$", "aaaab", True, 180_000);
   Run ("literal", "^a*?b$", "b", True, 500_000);
   Run ("bounded", "^a{2,8}?b$", "aaaab", True, 500_000);
   Run ("bounded_miss", "^a{2,8}?b$", 120 * 'a', False, 500_000);
   Run ("far", "^.*?b$", 480 * 'a' & 'b', True, 100_000);
   Run ("capture", "^.*?a(b)$", "xxxab", True, 350_000);
   --  The literal itself fails, so both versions try every candidate.
   Run ("failed_literal", "^.*?ab$", 128 * 'a', False, 15_000);
   --  The final assertion fails until the end. Both answers agree, but
   --  the old code skips every second candidate.
   Run ("failed_suffix", "^.*?a$", 129 * 'a', True, 15_000);
end Bench_Lazy;
