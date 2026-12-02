package body Unicode_Text.Owned.Growing
  with SPARK_Mode
is
   procedure Reserve (S : in out Owned_String; Minimum : Natural) is
   begin
      if Minimum > Capacity (S) then
         Reallocate (S, Minimum);
      end if;
   end Reserve;

   procedure Replace_Slice
     (S     : in out Owned_String;
      First : Positive;
      Count : Natural;
      Item  : String)
   is
      Before   : constant String := To_String (S)
      with Ghost => Static;
      Required : constant Natural :=
        Byte_Length (S) - Byte_Count (S, First, Count) + Item'Length;
   begin
      Reserve (S, Capacity_For (Capacity (S), Required));
      UTF_8.Editing.Lemma_Equal_Byte_Count
        (Before, To_String (S), First, Count);
      Owned.Replace_Slice (S, First, Count, Item);
   end Replace_Slice;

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
