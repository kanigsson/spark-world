package Unicode_Text.UTF_8.Editing
  with SPARK_Mode, Always_Terminates
is
   function Has_Slice
     (S : String; First : Positive; Count : Natural) return Boolean
   is (Is_Valid_UTF_8 (S)
       and then First - 1 <= Code_Point_Length (S)
       and then Count <= Code_Point_Length (S) - (First - 1));

   function Byte_Count
     (S : String; First : Positive; Count : Natural) return Natural
   with
     Pre  => Has_Slice (S, First, Count),
     Post =>
       (Runtime => Byte_Count'Result <= S'Length,
        Static  => Byte_Count'Result = Slice (S, First, Count)'Length);

   procedure Lemma_Equal_Byte_Count
     (Left, Right : String; First : Positive; Count : Natural)
   with
     Ghost => Static,
     Pre   =>
       Has_Slice (Left, First, Count)
       and then Is_Valid_UTF_8 (Right)
       and then Model (Left) = Model (Right),
     Post  =>
       Has_Slice (Right, First, Count)
       and then Byte_Count (Left, First, Count)
                = Byte_Count (Right, First, Count);

   --  Replace Count scalars from First. Reuse the bytes of the removed
   --  range before consuming spare capacity.
   procedure Replace_Slice
     (Buffer : in out String;
      Used   : in out Natural;
      First  : Positive;
      Count  : Natural;
      Item   : String)
   with
     Global => null,
     Pre    =>
       Used <= Buffer'Length
       and then Is_Valid_UTF_8 (Item)
       and then (declare
                   Active : String renames
                     Buffer (Buffer'First .. (Buffer'First - 1) + Used);
                 begin
                   Has_Slice (Active, First, Count)
                   and then Item'Length
                            <= Buffer'Length
                               - (Used - Byte_Count (Active, First, Count))),
     Post   =>
       (Runtime => Used <= Buffer'Length,
        Static  =>
          Is_Valid_UTF_8 (Prefix_Bytes (Buffer, Used))
          and then Used
                   = Used'Old
                     - Byte_Count
                         (Prefix_Bytes (Buffer'Old, Used'Old), First, Count)
                     + Item'Length
          and then Is_Replacement
                     (Model (Prefix_Bytes (Buffer'Old, Used'Old)),
                      To_Big_Integer (First),
                      To_Big_Integer (Count),
                      Model (Item),
                      Model (Prefix_Bytes (Buffer, Used))));
end Unicode_Text.UTF_8.Editing;
