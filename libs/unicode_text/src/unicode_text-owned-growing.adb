package body Unicode_Text.Owned.Growing
  with SPARK_Mode
is
   procedure Reserve (S : in out Owned_String; Minimum : Natural) is
   begin
      if Minimum > Capacity (S) then
         Reallocate (S, Minimum);
      end if;
   end Reserve;

   procedure Append (S : in out Owned_String; Item : String) is
   begin
      Reserve (S, Capacity_For (Capacity (S), Byte_Length (S) + Item'Length));
      Owned.Append (S, Item);
   end Append;

   procedure Append (S : in out Owned_String; Item : Scalar_Value) is
   begin
      Reserve
        (S,
         Capacity_For
           (Capacity (S),
            Byte_Length (S) + Natural (UTF_8.Encoding_Width (Item))));
      Owned.Append (S, Item);
   end Append;
end Unicode_Text.Owned.Growing;
