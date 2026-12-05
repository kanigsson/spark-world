--  End-to-end theorems for the public decoder calls. Sent is a universally
--  quantified proof input. The executable decoders never receive it.

package Reed_Solomon.Guarantees
  with SPARK_Mode, Pure, Ghost, Always_Terminates
is
   procedure Recover_Erasures
     (Sent : Block; Received : in out Block; I, J : Shard_Id)
   with
     Pre  => Valid (Sent) and Matches (Sent, Received, I, J),
     Post => Received = Sent;

   procedure Correct_Unknown
     (Sent     : Block;
      Received : in out Block;
      Damaged  : Shard_Id;
      Status   : out Decode_Status;
      Location : out Shard_Id)
   with
     Pre  => Valid (Sent) and Matches (Sent, Received, Damaged, Damaged),
     Post =>
       Received = Sent
       and then (if Received'Old = Sent
                 then Status = Clean
                 else Status = Repaired and Location = Damaged);
end Reed_Solomon.Guarantees;
