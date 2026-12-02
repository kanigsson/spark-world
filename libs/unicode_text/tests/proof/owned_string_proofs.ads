with Unicode_Text.Owned;
with Unicode_Text.UTF_8;

package Owned_String_Proofs
  with SPARK_Mode, Always_Terminates
is
   use type Unicode_Text.Owned.Buffer_Access;

   procedure Build_And_Release
     (First, Second : Unicode_Text.Scalar_Value;
      Stop_Early    : Boolean;
      Count         : out Natural)
   with Post => Count = (if Stop_Early then 1 else 2);
   procedure Edit_And_Release
     (Left, Middle, Right : Unicode_Text.Scalar_Value; Length : out Natural)
   with Post => Length = 2;

   procedure Adopt_And_Reuse
     (Buffer : in out Unicode_Text.Owned.Buffer_Access;
      Used   : Natural;
      Tail   : String;
      Count  : out Natural)
   with
     Pre  =>
       Buffer /= null
       and then Used <= Buffer'Length
       and then (if Used > 0
                 then
                   Unicode_Text.UTF_8.Is_Valid_UTF_8
                     (Buffer (Buffer'First .. Buffer'First + (Used - 1))))
       and then Unicode_Text.UTF_8.Is_Valid_UTF_8 (Tail)
       and then Tail'Length <= Natural'Last - Used,
     Post => Buffer = null and then Count = Used + Tail'Length;
end Owned_String_Proofs;
