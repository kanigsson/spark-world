with Host_IO;       use Host_IO;
with Host_IO.Files; use Host_IO.Files;

procedure Proper_Use (Path : String; Result : out Status) with SPARK_Mode is
   F : File;
begin
   Open (F, Path, Read_Only, Result);
   if Result = Ok then
      pragma Assert (Access_Mode (F) = Read_Only);
      Close (F, Result);
   end if;
   pragma Assert (Reclaimed (F));
end Proper_Use;
