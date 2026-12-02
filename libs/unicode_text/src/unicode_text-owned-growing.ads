package Unicode_Text.Owned.Growing
  with SPARK_Mode, Always_Terminates
is
   --  Reserve is exact when it grows. Append doubles when possible and
   --  always leaves enough capacity for the entire item.
   procedure Reserve (S : in out Owned_String; Minimum : Natural)
   with
     Global => null,
     Post   =>
       (Runtime =>
          Capacity (S) = Natural'Max (Minimum, Capacity (S)'Old)
          and Byte_Length (S) = Byte_Length (S)'Old,
        Static  => Model (S) = Model (S)'Old);

   function Capacity_For (Current, Required : Natural) return Natural
   is (if Required <= Current
       then Current
       elsif Current > Natural'Last / 2
       then Natural'Last
       else Natural'Max (Required, 2 * Current));

   procedure Append (S : in out Owned_String; Item : String)
   with
     Global => null,
     Pre    =>
       UTF_8.Is_Valid_UTF_8 (Item)
       and then Item'Length <= Natural'Last - Byte_Length (S),
     Post   =>
       (Runtime =>
          Byte_Length (S) = Byte_Length (S)'Old + Item'Length
          and Capacity (S) = Capacity_For (Capacity (S)'Old, Byte_Length (S)),
        Static  =>
          Models.Is_Concatenation
            (Model (S)'Old, UTF_8.Model (Item), Model (S)));

   procedure Append (S : in out Owned_String; Item : Scalar_Value)
   with
     Global => null,
     Pre    =>
       Natural (UTF_8.Encoding_Width (Item)) <= Natural'Last - Byte_Length (S),
     Post   =>
       (Runtime =>
          Byte_Length (S)
          = Byte_Length (S)'Old + Natural (UTF_8.Encoding_Width (Item))
          and Capacity (S) = Capacity_For (Capacity (S)'Old, Byte_Length (S)),
        Static  => Models.Is_Append (Model (S)'Old, Item, Model (S)));
end Unicode_Text.Owned.Growing;
