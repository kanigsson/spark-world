with Store; use Store;

package body Clients
  with SPARK_Mode
is
   procedure Replace (K : Key; V : Value) is
   begin
      Commit (Updated (View, K, V));
   end Replace;

   procedure Swap (A, B : Key) is
   begin
      Commit (Swapped (View, A, B));
   end Swap;

   procedure Transfer (From, Into : Key; Amount : Value) is
   begin
      Commit (Transferred (View, From, Into, Amount));
   end Transfer;

   function Apply (M : Map; Changes : Edits) return Map is
      Target : Map := M;
   begin
      for I in Changes'Range loop
         Target (Changes (I).K) := Changes (I).V;
         pragma
           Loop_Invariant
             (for all K in Key =>
                (if (for all J in Changes'First .. I => Changes (J).K /= K)
                 then Target (K) = M (K)));
         pragma
           Loop_Invariant
             (for all J in Changes'First .. I =>
                (if (for all P in Changes'First .. I =>
                       P <= J or Changes (P).K /= Changes (J).K)
                 then Target (Changes (J).K) = Changes (J).V));
      end loop;
      return Target;
   end Apply;

   procedure Batch (Changes : Edits) is
   begin
      Commit (Apply (View, Changes));
   end Batch;
end Clients;
