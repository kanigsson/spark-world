package body Reed_Solomon.Field
  with SPARK_Mode
is
   procedure Lemma_Linear (S : Shard_Id; X, Y : Byte) is null;

   --  Reciprocal of the sum of the two locators in GF(256).
   Inverse : constant array (Shard_Id, Shard_Id) of Byte :=
     [[0, 16#48#, 16#70#, 16#60#, 16#39#, 16#ED#],
      [16#48#, 0, 16#90#, 16#E0#, 16#C0#, 16#72#],
      [16#70#, 16#90#, 0, 16#3D#, 16#DD#, 16#9D#],
      [16#60#, 16#E0#, 16#3D#, 0, 16#7A#, 16#A7#],
      [16#39#, 16#C0#, 16#DD#, 16#7A#, 0, 16#F4#],
      [16#ED#, 16#72#, 16#9D#, 16#A7#, 16#F4#, 0]];

   function Product (Factor, X : Byte) return Byte
   is (declare
         X2   : constant Byte := Double (X);
         X4   : constant Byte := Double (X2);
         X8   : constant Byte := Double (X4);
         X16  : constant Byte := Double (X8);
         X32  : constant Byte := Double (X16);
         X64  : constant Byte := Double (X32);
         X128 : constant Byte := Double (X64);
       begin
         (if (Factor and 1) /= 0 then X else 0)
         xor (if (Factor and 2) /= 0 then X2 else 0)
         xor (if (Factor and 4) /= 0 then X4 else 0)
         xor (if (Factor and 8) /= 0 then X8 else 0)
         xor (if (Factor and 16) /= 0 then X16 else 0)
         xor (if (Factor and 32) /= 0 then X32 else 0)
         xor (if (Factor and 64) /= 0 then X64 else 0)
         xor (if (Factor and 128) /= 0 then X128 else 0));

   function Divide (I, J : Shard_Id; X : Byte) return Byte
   is (Product (Inverse (I, J), X));

   procedure Lemma_Injective (I, J : Shard_Id; X, Y : Byte) is null;
end Reed_Solomon.Field;
