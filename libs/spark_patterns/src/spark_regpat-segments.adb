package body Spark_Regpat.Segments
  with SPARK_Mode
is
   function Find
     (Code : Tape; First, Stop : Address; Mode : Target) return Address
   is
      PC    : Address := First;
      Depth : Address := 0;
   begin
      while PC < Stop loop
         pragma Loop_Variant (Increases => PC);
         pragma Loop_Invariant (PC >= First and Depth <= PC);
         pragma
           Loop_Invariant
             (Static =>
                Delimiter (Code, First, Stop, 0, Mode)
                = Delimiter (Code, PC, Stop, Depth, Mode));
         if Codec.Read (Code, PC + 1) >= 32 then
            PC := PC + 1;
         else
            declare
               H : constant Codec.Layout := Codec.Inspect (Code, PC);
            begin
               if Delimits (H.Op, Depth, Mode) then
                  return PC;
               end if;
               Depth := Nesting (H.Op, Depth);
               PC := Natural'Min (Stop, PC + H.Size);
            end;
         end if;
      end loop;
      return Stop;
   end Find;
end Spark_Regpat.Segments;
