package body Host_IO.Owners
  with SPARK_Mode => Off
is
   function Released (O : Owner) return Boolean
   is (O.Id = Empty);
   function Value (O : Owner) return Identifier
   is (O.Id);
   procedure Bind (O : in out Owner; Id : Identifier) is
   begin
      O.Id := Id;
   end Bind;
   procedure Invalidate (O : in out Owner) is
   begin
      O.Id := Empty;
   end Invalidate;
end Host_IO.Owners;
