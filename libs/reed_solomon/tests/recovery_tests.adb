with Reed_Solomon; use Reed_Solomon;
with Test_Checks;  use Test_Checks;

procedure Recovery_Tests is
   use type Byte;
   --  Generated independently with reedsolo 1.7.0, RSCodec(2).encode.
   Vectors  : constant Block (7 .. 12) :=
     [[1, 2, 3, 4, 4, 0],
      [16#ff#, 0, 16#80#, 16#47#, 16#49#, 16#71#],
      [0, 0, 0, 1, 3, 2],
      [1, 0, 0, 0, 16#1f#, 16#1e#],
      [16#53#, 16#50#, 16#41#, 16#52#, 16#64#, 16#74#],
      [16#a5#, 16#d3#, 16#61#, 16#fe#, 16#6f#, 16#86#]];
   Received : Block (Vectors'Range);
   Status   : Decode_Status;
   Location : Shard_Id;

   procedure Damage (B : in out Block; S : Shard_Id; Mask : Byte) is
   begin
      for C of B loop
         C (S) := C (S) xor Mask;
      end loop;
   end Damage;
begin
   Start ("Reed-Solomon", Stop_On_Fail => True);
   Received := Vectors;
   Damage (Received, P, 123);
   Damage (Received, Q, 234);
   Encode (Received);
   Check (Received = Vectors, "systematic encoding and reference parity");
   Correct (Received, Status, Location);
   Check (Status = Clean and Received = Vectors, "clean");

   for I in Shard_Id loop
      for J in Shard_Id loop
         Received := Vectors;
         Damage (Received, I, 16#a7#);
         Damage (Received, J, 16#9c#);
         Recover (Received, I, J);
         Check (Received = Vectors, "known erasure(s)" & I'Image & J'Image);
      end loop;
      for Mask in Byte range 1 .. Byte'Last loop
         Received := Vectors;
         --  Include unchanged bytes and differing error values in one shard.
         Received (9) (I) := Received (9) (I) xor Mask;
         Received (12) (I) := Received (12) (I) xor (Mask xor 16#81#);
         Correct (Received, Status, Location);
         Check
           (Status = Repaired and Location = I and Received = Vectors,
            "unknown corrupt shard" & I'Image & Mask'Image);
      end loop;
   end loop;

   Received := Vectors;
   Received (8) (P) := Received (8) (P) xor 1;
   Received (11) (Q) := Received (11) (Q) xor 2;
   declare
      Before : constant Block := Received;
   begin
      Correct (Received, Status, Location);
      Check
        (Status = Uncorrectable and Received = Before,
         "two inconsistent shard locations, input preserved");
   end;

   --  Two changes can also put us one shard from a different valid block.
   declare
      B : Block := [1 => [0, 0, 0, 0, 3, 2]];
   begin
      Correct (B, Status, Location);
      Check
        (Status = Repaired and Location = D3 and B (1) = Vectors (9),
         "nearest valid block outside the guaranteed radius");
   end;

   declare
      Empty : Block (1 .. 0);
      Last  : Block (Positive'Last .. Positive'Last) :=
        [others => Vectors (8)];
   begin
      Encode (Empty);
      Recover (Empty, Q, P);
      Correct (Empty, Status, Location);
      Check (Status = Clean, "empty payload");
      Damage (Last, D2, 55);
      Correct (Last, Status, Location);
      Check
        (Status = Repaired
         and Location = D2
         and Last (Positive'Last) = Vectors (8),
         "upper index bound");
   end;
   Report;
end Recovery_Tests;
