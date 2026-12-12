package body Pair_Client
  with SPARK_Mode
is
   procedure Update_Pair (A, B : Index; X, Y : Value; OK : out Boolean) is
      M : Map := Contents (Snapshot);
      procedure Replace (I : Index; V : Value)
      with
        Pre  => Sorted (M) and I <= Length (M),
        Post =>
          Sorted (M)
          and then Length (M) = Length (M'Old)
          and then Item (M, I) = (Item (M'Old, I).K, V)
          and then (for all J in 1 .. Length (M) =>
                      (if J /= I then Item (M, J) = Item (M'Old, J)))
      is
         Status : Outcome;
         N      : Count;
         K      : constant Key := Item (M, I).K;
      begin
         Put (M, K, V, Status, N);
         pragma Assert (N < I);
         pragma Assert (N + 1 = I);
         pragma Assert (Status = Replaced);
      end Replace;
   begin
      Replace (A, X);
      Replace (B, Y);
      Commit (M, OK);
   end Update_Pair;
end Pair_Client;
