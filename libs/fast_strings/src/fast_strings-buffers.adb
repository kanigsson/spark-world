package body Fast_Strings.Buffers
  with SPARK_Mode
is
   procedure Put (Output : in out String; Offset : Natural; Part : String) is
   begin
      if Part'Length > 0 then
         Output
           (Output'First
            + Offset
            .. Output'First + (Offset + Part'Length - 1)) :=
           Part;
      end if;
   end Put;

end Fast_Strings.Buffers;
