with SPARK.Big_Integers; use SPARK.Big_Integers;
with Unicode_Text.Models;
with Unicode_Text.UTF_8;
with Unicode_Text.UTF_8.Editing;

package Unicode_Text.Owned
  with SPARK_Mode, Always_Terminates
is
   use type Models.Text;

   --  The default value owns no allocation and can be used immediately.
   type Owned_String is limited private
   with
     Default_Initial_Condition => Is_Reclaimed (Owned_String),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");

   function Is_Reclaimed (S : Owned_String) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");

   function Capacity (S : Owned_String) return Natural
   with Global => null, Post => (Capacity'Result = 0) = Is_Reclaimed (S);

   function Byte_Length (S : Owned_String) return Natural
   with Global => null, Post => Byte_Length'Result <= Capacity (S);

   function Model (S : Owned_String) return Models.Text
   with
     Ghost  => Static,
     Global => null,
     Post   =>
       (if Byte_Length (S) = 0
        then Model'Result = Models.Scalar_Sequences.Empty_Sequence);

   function To_String (S : Owned_String) return String
   with
     Global => null,
     Post   =>
       (Runtime =>
          To_String'Result'First = 1
          and then To_String'Result'Length = Byte_Length (S)
          and then UTF_8.Is_Valid_UTF_8 (To_String'Result),
        Static  => UTF_8.Model (To_String'Result) = Model (S));

   function Code_Point_Length (S : Owned_String) return Natural
   with
     Post =>
       (Runtime => Code_Point_Length'Result <= Byte_Length (S),
        Static  =>
          To_Big_Integer (Code_Point_Length'Result)
          = Models.Scalar_Sequences.Length (Model (S)));

   function Byte_Count
     (S : Owned_String; First : Positive; Count : Natural) return Natural
   with
     Pre  =>
       First - 1 <= Code_Point_Length (S)
       and then Count <= Code_Point_Length (S) - (First - 1),
     Post =>
       (Runtime => Byte_Count'Result <= Byte_Length (S),
        Static  =>
          Byte_Count'Result
          = UTF_8.Editing.Byte_Count (To_String (S), First, Count));

   procedure Replace_Slice
     (S     : in out Owned_String;
      First : Positive;
      Count : Natural;
      Item  : String)
   with
     Pre  =>
       First - 1 <= Code_Point_Length (S)
       and then Count <= Code_Point_Length (S) - (First - 1)
       and then UTF_8.Is_Valid_UTF_8 (Item)
       and then Item'Length
                <= Capacity (S)
                   - (Byte_Length (S) - Byte_Count (S, First, Count)),
     Post =>
       (Runtime =>
          Byte_Length (S)
          = Byte_Length (S)'Old
            - Byte_Count (S, First, Count)'Old
            + Item'Length
          and Capacity (S) = Capacity (S)'Old,
        Static  =>
          Models.Is_Replacement
            (Model (S)'Old,
             To_Big_Integer (First),
             To_Big_Integer (Count),
             UTF_8.Model (Item),
             Model (S)));

   --  Pool-specific owning pointer. Adopt consumes the allocation and treats
   --  the first Used bytes as text, leaving the remaining capacity available.
   type Buffer_Access is access String;

   procedure Adopt
     (S : in out Owned_String; Buffer : in out Buffer_Access; Used : Natural)
   with
     Global => null,
     Pre    =>
       Is_Reclaimed (S)
       and then Buffer /= null
       and then Used <= Buffer'Length
       and then (if Used > 0
                 then
                   UTF_8.Is_Valid_UTF_8
                     (Buffer (Buffer'First .. Buffer'First + (Used - 1)))),
     Post   =>
       (Runtime =>
          Buffer = null
          and Capacity (S) = Natural'(Buffer'Length)'Old
          and Byte_Length (S) = Used,
        Static  =>
          To_String (S) = UTF_8.Prefix_Bytes (Buffer.all, Used)'Old
          and Model (S)
              = UTF_8.Model (UTF_8.Prefix_Bytes (Buffer.all, Used))'Old);

   procedure Create (S : in out Owned_String; Byte_Capacity : Natural)
   with
     Global => null,
     Pre    => Is_Reclaimed (S),
     Post   => Capacity (S) = Byte_Capacity and then Byte_Length (S) = 0;

   --  Both overloads write into existing storage.
   procedure Append (S : in out Owned_String; Item : String)
   with
     Global => null,
     Pre    =>
       UTF_8.Is_Valid_UTF_8 (Item)
       and then Item'Length <= Capacity (S) - Byte_Length (S),
     Post   =>
       (Runtime =>
          Capacity (S) = Capacity (S)'Old
          and Byte_Length (S) = Byte_Length (S)'Old + Item'Length,
        Static  =>
          Models.Is_Concatenation
            (Model (S)'Old, UTF_8.Model (Item), Model (S)));

   procedure Append (S : in out Owned_String; Item : Scalar_Value)
   with
     Global => null,
     Pre    =>
       Natural (UTF_8.Encoding_Width (Item)) <= Capacity (S) - Byte_Length (S),
     Post   =>
       (Runtime =>
          Capacity (S) = Capacity (S)'Old
          and Byte_Length (S)
              = Byte_Length (S)'Old + Natural (UTF_8.Encoding_Width (Item)),
        Static  => Models.Is_Append (Model (S)'Old, Item, Model (S)));

   procedure Clear (S : in out Owned_String)
   with
     Global => null,
     Post   => Byte_Length (S) = 0 and Capacity (S) = Capacity (S)'Old;

   --  The copy has exactly enough capacity for the active bytes.
   procedure Clone (Source : Owned_String; Target : in out Owned_String)
   with
     Global => null,
     Pre    => Is_Reclaimed (Target),
     Post   =>
       (Runtime =>
          Capacity (Target) = Byte_Length (Source)
          and then Byte_Length (Target) = Byte_Length (Source),
        Static  => Model (Target) = Model (Source));

   procedure Destroy (S : in out Owned_String)
   with Global => null, Post => Is_Reclaimed (S) and then Byte_Length (S) = 0;

private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   function Valid (S : Owned_String) return Boolean;

   type Owned_String is limited record
      Data : Buffer_Access;
      Used : Natural := 0;
   end record
   with Type_Invariant => Valid (Owned_String);

   function Is_Reclaimed (S : Owned_String) return Boolean
   is (S.Data = null);
   function Capacity (S : Owned_String) return Natural
   is (if S.Data = null then 0 else S.Data'Length);
   function Byte_Length (S : Owned_String) return Natural
   is (S.Used);

   function Valid (S : Owned_String) return Boolean
   is (if S.Data = null
       then S.Used = 0
       else
         S.Data'Length > 0
         and then S.Used <= S.Data'Length
         and then (S.Used = 0
                   or else UTF_8.Is_Valid_UTF_8
                             (S.Data
                                (S.Data'First
                                 .. S.Data'First + (S.Used - 1)))));

   function Active_Bytes (S : Owned_String) return String
   is (if S.Used = 0
       then ""
       else S.Data (S.Data'First .. S.Data'First + (S.Used - 1)))
   with Pre => Valid (S);

   function Model (S : Owned_String) return Models.Text
   is (UTF_8.Model (Active_Bytes (S)));

   procedure Reallocate (S : in out Owned_String; Size : Positive)
   with
     Pre  => Valid (S) and then Size > Capacity (S),
     Post =>
       (Runtime =>
          Valid (S)
          and Capacity (S) = Size
          and Byte_Length (S) = Byte_Length (S)'Old,
        Static  => Model (S) = Model (S)'Old);
end Unicode_Text.Owned;
