package body Arena
  with SPARK_Mode
is
   procedure Allocate (N : Cell; Start : out Address) is
      Run  : Address := 0;
      Free : Address := 0;
   begin
      Start := 0;
      for I in Cell loop
         if Owner (I) = 0 then
            Free := Free + 1;
            Run := Run + 1;
            if Run = N and Start = 0 then
               Start := I - N + 1;
            end if;
         else
            Run := 0;
         end if;
      end loop;
      Fragmented := Start = 0 and Free >= N;
      if Start /= 0 then
         Span (Start) := N;
         for I in Cell loop
            if I >= Start and I < Start + N then
               Owner (I) := Start;
            end if;
         end loop;
      end if;
   end Allocate;
   procedure Release (Start : Cell) is
   begin
      for I in Cell loop
         if Owner (I) = Start then
            Owner (I) := 0;
         end if;
      end loop;
      Span (Start) := 0;
   end Release;
   procedure Try_Release (Start : Cell; Released : out Boolean) is
   begin
      Released := Span (Start) /= 0;
      if Released then
         Release (Start);
      end if;
   end Try_Release;
end Arena;
