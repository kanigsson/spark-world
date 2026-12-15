with KV_Model; use KV_Model;
with Store;    use Store;

--  All four operations publish one complete snapshot. No client reads
--  device words or depends on how a backend prepares the snapshot.

package Clients
  with SPARK_Mode
is
   procedure Replace (K : Key; V : Value)
   with
     Pre          => Valid,
     Post         => Valid and View = Updated (View'Old, K, V),
     Program_Exit =>
       Valid and (View = View'Old or View = Updated (View'Old, K, V));

   function Swapped (M : Map; A, B : Key) return Map
   is (Updated (Updated (M, A, M (B)), B, M (A)));

   procedure Swap (A, B : Key)
   with
     Pre          => Valid,
     Post         =>
       Valid
       and View = Swapped (View'Old, A, B)
       and View (A) = View'Old (B)
       and View (B) = View'Old (A),
     Program_Exit =>
       Valid and (View = View'Old or View = Swapped (View'Old, A, B));

   function Allowed (M : Map; From, Into : Key; Amount : Value) return Boolean
   is (From /= Into
       and M (From) >= Amount
       and M (Into) + Amount <= Value'Last);

   function Transferred (M : Map; From, Into : Key; Amount : Value) return Map
   is (Updated (Updated (M, From, M (From) - Amount), Into, M (Into) + Amount))
   with Pre => Allowed (M, From, Into, Amount);

   function Total (M : Map) return Natural
   is (M (1) + M (2) + M (3));

   procedure Transfer (From, Into : Key; Amount : Value)
   with
     Pre          => Valid and Allowed (View, From, Into, Amount),
     Post         =>
       Valid
       and View = Transferred (View'Old, From, Into, Amount)
       and Total (View) = Total (View'Old),
     Program_Exit =>
       Valid
       and Total (View) = Total (View'Old)
       and (View = View'Old
            or View = Transferred (View'Old, From, Into, Amount));

   --  A zero deletes the key. Repeated keys use the last edit.
   type Edit is record
      K : Key;
      V : Value;
   end record;
   type Edits is array (Positive range <>) of Edit;
   function Apply (M : Map; Changes : Edits) return Map
   with
     Post =>
       (for all K in Key =>
          (if (for all E of Changes => E.K /= K)
           then Apply'Result (K) = M (K)))
       and (for all I in Changes'Range =>
              (if (for all J in Changes'Range =>
                     J <= I or Changes (J).K /= Changes (I).K)
               then Apply'Result (Changes (I).K) = Changes (I).V));

   procedure Batch (Changes : Edits)
   with
     Pre          => Valid,
     Post         => Valid and View = Apply (View'Old, Changes),
     Program_Exit =>
       Valid and (View = View'Old or View = Apply (View'Old, Changes));
end Clients;
