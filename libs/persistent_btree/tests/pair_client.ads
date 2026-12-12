with B_Plus_Trees;       use B_Plus_Trees;
with B_Plus_Trees.Files; use B_Plus_Trees.Files;

package Pair_Client
  with SPARK_Mode
is
   function Updated
     (Before, After : Tree; A, B : Index; X, Y : Value) return Boolean
   is (Valid (After)
       and then Length (Contents (After)) = Length (Contents (Before))
       and then (for all I in 1 .. Length (Contents (Before)) =>
                   Item (Contents (After), I)
                   = (Item (Contents (Before), I).K,
                      (if I = A
                       then X
                       elsif I = B
                       then Y
                       else Item (Contents (Before), I).V))))
   with Ghost;

   --  Both replacements become visible together. All keys and every
   --  other value are preserved, including on program exit.
   procedure Update_Pair (A, B : Index; X, Y : Value; OK : out Boolean)
   with
     Global       => (In_Out => State),
     Pre          =>
       Is_Open
       and Valid (Snapshot)
       and A < B
       and B <= Length (Contents (Snapshot)),
     Post         =>
       (Is_Open = OK)
       and (Updated (Snapshot'Old, Snapshot, A, B, X, Y)
            or (not OK and Snapshot = Snapshot'Old)),
     Program_Exit =>
       Updated (Snapshot'Old, Snapshot, A, B, X, Y) or Snapshot = Snapshot'Old;
end Pair_Client;
