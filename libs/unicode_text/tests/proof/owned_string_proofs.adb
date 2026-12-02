with Unicode_Text.Read_Owned;
with Unicode_Text.Models;
with Unicode_Text.Owned.Growing;
with Unicode_Text.UTF_8;

package body Owned_String_Proofs
  with SPARK_Mode
is
   package Owned renames Unicode_Text.Owned;
   use type Unicode_Text.Models.Text;

   function Count_Scalars is new
     Unicode_Text.Read_Owned (Natural, Unicode_Text.UTF_8.Code_Point_Length);

   procedure Build_And_Release
     (First, Second : Unicode_Text.Scalar_Value;
      Stop_Early    : Boolean;
      Count         : out Natural)
   is
      S    : Owned.Owned_String;
      Copy : Owned.Owned_String;
   begin
      Owned.Create (S, Natural (Unicode_Text.UTF_8.Encoding_Width (First)));
      Owned.Append (S, First);
      pragma Assert (Static => Owned.Model (S) = [First]);
      if Stop_Early then
         Count := Count_Scalars (S);
         Owned.Destroy (S);
         pragma Assert (Owned.Is_Reclaimed (S));
         return;
      end if;
      Owned.Growing.Append (S, Second);
      pragma Assert (Static => Owned.Model (S) = [First, Second]);
      Owned.Clone (S, Copy);
      Owned.Destroy (S);
      pragma Assert (Owned.Is_Reclaimed (S));
      pragma Assert (Static => Owned.Model (Copy) = [First, Second]);
      Count := Count_Scalars (Copy);
      Owned.Destroy (Copy);
      pragma Assert (Owned.Is_Reclaimed (Copy));
   end Build_And_Release;

   procedure Edit_And_Release
     (Left, Middle, Right : Unicode_Text.Scalar_Value; Length : out Natural)
   is
      S : Owned.Owned_String;
   begin
      Owned.Create (S, 8);
      Owned.Append (S, Left);
      Owned.Append (S, Right);
      Owned.Growing.Replace_Slice
        (S, 2, 0, Unicode_Text.UTF_8.Encode_One (Middle));
      pragma Assert (Static => Owned.Model (S) = [Left, Middle, Right]);
      Owned.Replace_Slice (S, 2, 1, "");
      pragma Assert (Static => Owned.Model (S) = [Left, Right]);
      Length := Count_Scalars (S);
      Owned.Destroy (S);
      pragma Assert (Owned.Is_Reclaimed (S));
   end Edit_And_Release;

   procedure Adopt_And_Reuse
     (Buffer : in out Owned.Buffer_Access;
      Used   : Natural;
      Tail   : String;
      Count  : out Natural)
   is
      S                : Owned.Owned_String;
      Original         : constant Unicode_Text.Models.Text :=
        Unicode_Text.UTF_8.Model
          (Unicode_Text.UTF_8.Prefix_Bytes (Buffer.all, Used))
      with Ghost => Static;
      Initial_Capacity : constant Natural := Buffer'Length;
   begin
      Owned.Adopt (S, Buffer, Used);
      pragma Assert (Buffer = null);
      Owned.Growing.Reserve (S, Used + Tail'Length);
      Owned.Append (S, Tail);
      pragma
        Assert
          (Static =>
             Unicode_Text.Models.Is_Concatenation
               (Original, Unicode_Text.UTF_8.Model (Tail), Owned.Model (S)));
      Count := Owned.Byte_Length (S);
      Owned.Clear (S);
      pragma
        Assert (Owned.Capacity (S) = Natural'Max (Initial_Capacity, Count));
      pragma
        Assert
          (Static =>
             Owned.Model (S)
             = Unicode_Text.Models.Scalar_Sequences.Empty_Sequence);
      Owned.Growing.Append (S, Tail);
      pragma
        Assert (Static => Owned.Model (S) = Unicode_Text.UTF_8.Model (Tail));
      Owned.Destroy (S);
      pragma Assert (Owned.Is_Reclaimed (S));
   end Adopt_And_Reuse;

end Owned_String_Proofs;
