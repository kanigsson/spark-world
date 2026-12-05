with Reed_Solomon.Field; use Reed_Solomon.Field;

package body Reed_Solomon
  with SPARK_Mode
is
   function Changed (C : Column; S : Shard_Id; Delta_Byte : Byte) return Column
   with
     Post =>
       Sum (Changed'Result) = (Sum (C) xor Delta_Byte)
       and Moment (Changed'Result) = (Moment (C) xor Weight (S, Delta_Byte))
       and Changed'Result = (C with delta S => C (S) xor Delta_Byte)
   is
   begin
      Lemma_Linear (S, C (S), Delta_Byte);
      return (C with delta S => C (S) xor Delta_Byte);
   end Changed;

   function Fix_One (C : Column; S : Shard_Id) return Column
   is (Changed (C, S, Sum (C)));

   function Can_Repair (B : Block; S : Shard_Id) return Boolean
   is (for all C of B => Valid (Fix_One (C, S)));

   function Fix_Two (C : Column; I, J : Shard_Id) return Column
   with
     Pre  => I /= J,
     Post => Valid (Fix_Two'Result) and Matches (Fix_Two'Result, C, I, J)
   is
      --  Errors X and Y satisfy X xor Y = U. Substituting Y = U xor X
      --  into the weighted syndrome gives the dividend for X below.
      U : constant Byte := Sum (C);
      X : constant Byte := Divide (I, J, Moment (C) xor Weight (J, U));
   begin
      Lemma_Linear (J, U, X);
      return Changed (Changed (C, I, X), J, U xor X);
   end Fix_Two;

   procedure Recover (B : in out Block; I, J : Shard_Id) is
   begin
      for K in B'Range loop
         if I = J then
            B (K) := Fix_One (B (K), I);
         else
            B (K) := Fix_Two (B (K), I, J);
         end if;
         pragma
           Loop_Invariant
             (for all N in B'First .. K =>
                Valid (B (N)) and Matches (B (N), B'Loop_Entry (N), I, J));
      end loop;
   end Recover;

   procedure Encode (B : in out Block) is
   begin
      Recover (B, P, Q);
   end Encode;

   procedure Correct
     (B : in out Block; Status : out Decode_Status; Location : out Shard_Id) is
   begin
      Location := D0;
      if Valid (B) then
         Status := Clean;
         return;
      end if;
      for S in Shard_Id loop
         if Can_Repair (B, S) then
            Location := S;
            Recover (B, S, S);
            Status := Repaired;
            return;
         end if;
         pragma
           Loop_Invariant
             (for all T in Shard_Id'First .. S => not Can_Repair (B, T));
      end loop;
      Status := Uncorrectable;
   end Correct;

   --  Express A as two byte changes to B, then use the zero syndromes
   --  of both codewords to show that the changes must vanish.
   procedure Unique_Column (A, B : Column; I, J : Shard_Id)
   with
     Ghost,
     Pre  => Valid (A) and Valid (B) and Matches (A, B, I, J),
     Post => A = B
   is
      X    : constant Byte := A (I) xor B (I);
      Mid  : constant Column := Changed (B, I, X);
      Y    : constant Byte := A (J) xor Mid (J);
      Last : constant Column := Changed (Mid, J, Y);
   begin
      pragma Assert (A = Last);
      if I /= J then
         pragma Assert (X = Y);
         Lemma_Injective (I, J, X, 0);
      end if;
   end Unique_Column;

   procedure Lemma_Unique (A, B : Block; I, J : Shard_Id) is
   begin
      for K in A'Range loop
         Unique_Column (A (K), B (K), I, J);
         pragma Loop_Invariant (for all N in A'First .. K => A (N) = B (N));
      end loop;
   end Lemma_Unique;

   procedure Lemma_Can_Repair (Sent, Received : Block; S : Shard_Id) is
   begin
      for K in Sent'Range loop
         pragma
           Loop_Invariant
             (for all N in Sent'First .. K - 1 =>
                Valid (Fix_One (Received (N), S)));
         declare
            X        : constant Byte := Sent (K) (S) xor Received (K) (S);
            Restored : constant Column := Changed (Received (K), S, X);
         begin
            pragma Assert (Restored = Sent (K));
            pragma Assert (X = Sum (Received (K)));
            pragma Assert (Fix_One (Received (K), S) = Restored);
         end;
      end loop;
   end Lemma_Can_Repair;
end Reed_Solomon;
