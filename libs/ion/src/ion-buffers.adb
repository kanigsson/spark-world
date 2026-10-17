package body Ion.Buffers
  with SPARK_Mode
is
   procedure Append
     (Buffer : in out String;
      Used   : in out Natural;
      Item   : String;
      Status : in out Status_Type) is
   begin
      if Status /= OK then
         return;
      elsif Item'Length > Buffer'Length - Used then
         Status := Resource_Limit;
         return;
      end if;
      for J in Item'Range loop
         pragma Loop_Invariant (Used <= Buffer'Length - (Item'Last - J + 1));
         pragma Loop_Invariant (Used >= Used'Loop_Entry);
         Buffer (Buffer'First + Used) := Item (J);
         Used := Used + 1;
      end loop;
   end Append;
   procedure Put
     (Buffer : in out String;
      Used   : in out Natural;
      Item   : Character;
      Status : in out Status_Type) is
   begin
      Append (Buffer, Used, [Item], Status);
   end Put;
end Ion.Buffers;
