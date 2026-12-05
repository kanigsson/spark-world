with Interfaces;

package Reed_Solomon
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Byte is Interfaces.Unsigned_8;
   use type Byte;
   type Shard_Id is (D0, D1, D2, D3, P, Q);
   subtype Data_Id is Shard_Id range D0 .. D3;
   type Column is array (Shard_Id) of Byte with Default_Component_Value => 0;
   --  Each column holds the six bytes at one offset in the six shards.
   type Block is array (Positive range <>) of Column;

   --  The six coefficients, in descending order, must evaluate to zero
   --  at both 1 and 2 in GF(256) with primitive polynomial 16#11D#.
   function Valid (C : Column) return Boolean;
   function Valid (B : Block) return Boolean
   is (for all C of B => Valid (C));

   function Matches (A, B : Column; I, J : Shard_Id) return Boolean
   is (for all S in Shard_Id => (if S /= I and S /= J then A (S) = B (S)));
   function Matches (A, B : Block; I, J : Shard_Id) return Boolean
   is (A'First = B'First
       and then A'Last = B'Last
       and then (for all K in A'Range => Matches (A (K), B (K), I, J)));

   procedure Encode (B : in out Block)
   with Post => Valid (B) and Matches (B, B'Old, P, Q);

   --  True when the other five shards extend to a valid block.
   function Can_Repair (B : Block; S : Shard_Id) return Boolean;

   --  Supply the same index twice for a single erasure. The bytes in
   --  erased positions can have arbitrary initial values.
   procedure Recover (B : in out Block; I, J : Shard_Id)
   with
     Pre  => I /= J or else Can_Repair (B, I),
     Post => Valid (B) and Matches (B, B'Old, I, J);

   type Decode_Status is (Clean, Repaired, Uncorrectable);

   --  Location identifies the changed shard when Status is Repaired.
   procedure Correct
     (B : in out Block; Status : out Decode_Status; Location : out Shard_Id)
   with
     Contract_Cases =>
       (Valid (B)
        => Status = Clean and B = B'Old,
        (not Valid (B) and then (for some S in Shard_Id => Can_Repair (B, S)))
        =>
          Status = Repaired
          and then Valid (B)
          and then Matches (B, B'Old, Location, Location),
        others
        => Status = Uncorrectable and B = B'Old);

   --  Any two valid blocks agreeing on four shards are identical.
   --  Apply this to Recover's output and the sent block.
   procedure Lemma_Unique (A, B : Block; I, J : Shard_Id)
   with
     Ghost,
     Pre  => Valid (A) and Valid (B) and Matches (A, B, I, J),
     Post => A = B;

   --  Five intact shards imply that the decoder will accept. Its output
   --  is then uniquely the sent block, even without a supplied location.
   procedure Lemma_Can_Repair (Sent, Received : Block; S : Shard_Id)
   with
     Ghost,
     Pre  => Valid (Sent) and Matches (Sent, Received, S, S),
     Post => Can_Repair (Received, S);
private
   --  Multiplication by x modulo x**8 + x**4 + x**3 + x**2 + 1.
   function Double (X : Byte) return Byte
   is (Interfaces.Shift_Left (X, 1)
       xor (Interfaces.Shift_Right (X, 7) * 16#1d#));

   function Weight (S : Shard_Id; X : Byte) return Byte
   is (case S is
         when D0 => Double (Double (Double (Double (Double (X))))),
         when D1 => Double (Double (Double (Double (X)))),
         when D2 => Double (Double (Double (X))),
         when D3 => Double (Double (X)),
         when P  => Double (X),
         when Q  => X);

   function Sum (C : Column) return Byte
   is (C (D0) xor C (D1) xor C (D2) xor C (D3) xor C (P) xor C (Q));
   function Moment (C : Column) return Byte
   is (Weight (D0, C (D0))
       xor Weight (D1, C (D1))
       xor Weight (D2, C (D2))
       xor Weight (D3, C (D3))
       xor Weight (P, C (P))
       xor Weight (Q, C (Q)));
   function Valid (C : Column) return Boolean
   is (Sum (C) = 0 and Moment (C) = 0);

end Reed_Solomon;
