package body Reed_Solomon.Guarantees
  with SPARK_Mode
is
   procedure Recover_Erasures
     (Sent : Block; Received : in out Block; I, J : Shard_Id) is
   begin
      if I = J then
         Lemma_Can_Repair (Sent, Received, I);
      end if;
      Recover (Received, I, J);
      Lemma_Unique (Sent, Received, I, J);
   end Recover_Erasures;

   procedure Correct_Unknown
     (Sent     : Block;
      Received : in out Block;
      Damaged  : Shard_Id;
      Status   : out Decode_Status;
      Location : out Shard_Id)
   is
      Before : constant Block := Received;
   begin
      if Valid (Received) then
         Lemma_Unique (Sent, Received, Damaged, Damaged);
         Correct (Received, Status, Location);
      else
         pragma Assert (Before /= Sent);
         Lemma_Can_Repair (Sent, Received, Damaged);
         pragma Assert (for some S in Shard_Id => Can_Repair (Received, S));
         Correct (Received, Status, Location);
         pragma Assert (Status = Repaired);
         Lemma_Unique (Sent, Received, Damaged, Location);
         if Location /= Damaged then
            pragma Assert (Before = Sent);
         end if;
      end if;
   end Correct_Unknown;
end Reed_Solomon.Guarantees;
