with Ada.Unchecked_Deallocation;

package body Unicode_Text.Owned
  with SPARK_Mode
is
   procedure Free is new Ada.Unchecked_Deallocation (String, Buffer_Access);

   function To_String (S : Owned_String) return String
   with
     Refined_Post =>
       (Runtime =>
          To_String'Result'First = 1
          and then To_String'Result'Length = S.Used
          and then UTF_8.Is_Valid_UTF_8 (To_String'Result),
        Static  =>
          To_String'Result = Active_Bytes (S)
          and then UTF_8.Model (To_String'Result)
                   = UTF_8.Model (Active_Bytes (S)))
   is
      Result : constant String (1 .. S.Used) := Active_Bytes (S);
   begin
      UTF_8.Lemma_Concatenation (Active_Bytes (S), "", Result);
      return Result;
   end To_String;

   function Code_Point_Length (S : Owned_String) return Natural is
   begin
      if S.Used = 0 then
         return 0;
      end if;
      return
        UTF_8.Code_Point_Length
          (S.Data (S.Data'First .. S.Data'First + (S.Used - 1)));
   end Code_Point_Length;

   function Byte_Count
     (S : Owned_String; First : Positive; Count : Natural) return Natural is
   begin
      UTF_8.Editing.Lemma_Equal_Byte_Count
        (Active_Bytes (S), To_String (S), First, Count);
      if S.Used = 0 then
         return 0;
      end if;
      return
        UTF_8.Editing.Byte_Count
          (S.Data (S.Data'First .. S.Data'First + (S.Used - 1)), First, Count);
   end Byte_Count;

   procedure Replace_Slice
     (S     : in out Owned_String;
      First : Positive;
      Count : Natural;
      Item  : String) is
   begin
      if S.Data /= null then
         UTF_8.Editing.Lemma_Equal_Byte_Count
           (Active_Bytes (S), To_String (S), First, Count);
         UTF_8.Editing.Replace_Slice (S.Data.all, S.Used, First, Count, Item);
      end if;
   end Replace_Slice;

   procedure Adopt
     (S : in out Owned_String; Buffer : in out Buffer_Access; Used : Natural)
   is
   begin
      if Buffer'Length = 0 then
         Free (Buffer);
      else
         S.Data := Buffer;
         Buffer := null;
      end if;
      S.Used := Used;
   end Adopt;

   procedure Create (S : in out Owned_String; Byte_Capacity : Natural) is
   begin
      if Byte_Capacity > 0 then
         S.Data := new String'(1 .. Byte_Capacity => Character'First);
      end if;
      S.Used := 0;
   end Create;

   procedure Append (S : in out Owned_String; Item : String) is
      Before : constant String := Active_Bytes (S)
      with Ghost => Static;
   begin
      if Item'Length > 0 then
         declare
            First : constant Positive := S.Data'First + S.Used;
            Last  : constant Positive := First + (Item'Length - 1);
         begin
            S.Data (First .. Last) := Item;
            S.Used := S.Used + Item'Length;
            UTF_8.Lemma_Concatenation
              (Before, Item, S.Data (S.Data'First .. Last));
         end;
      end if;
   end Append;

   procedure Append (S : in out Owned_String; Item : Scalar_Value) is
   begin
      Append (S, UTF_8.Encode_One (Item));
   end Append;

   procedure Clear (S : in out Owned_String) is
   begin
      S.Used := 0;
   end Clear;

   procedure Clone (Source : Owned_String; Target : in out Owned_String) is
   begin
      Create (Target, Source.Used);
      if Source.Used > 0 then
         Append
           (Target,
            Source.Data
              (Source.Data'First .. Source.Data'First + (Source.Used - 1)));
      end if;
   end Clone;

   procedure Destroy (S : in out Owned_String) is
   begin
      Free (S.Data);
      S.Used := 0;
   end Destroy;

   procedure Reallocate (S : in out Owned_String; Size : Positive) is
      Fresh : Buffer_Access := new String'(1 .. Size => Character'First);
   begin
      if S.Used > 0 then
         Fresh (1 .. S.Used) :=
           S.Data (S.Data'First .. S.Data'First + (S.Used - 1));
         UTF_8.Lemma_Concatenation (Active_Bytes (S), "", Fresh (1 .. S.Used));
      end if;
      Free (S.Data);
      S.Data := Fresh;
   end Reallocate;
end Unicode_Text.Owned;
