with Ada.Unchecked_Deallocation;

package body Sequence_Diffs.Classes
  with SPARK_Mode
is
   procedure Prove_Equivalent (Text : Sequence; Id : Numbers)
   with
     Ghost,
     Pre  =>
       Text'First = 1
       and then Id'First = 1
       and then Id'Last = Text'Last
       and then (for all K in Text'Range =>
                   Id (K) in 1 .. K
                   and then Text (Id (K)) = Text (K)
                   and then (for all J in 1 .. Id (K) - 1 =>
                               Text (J) /= Text (K))),
     Post => Equivalent (Text, Id)
   is
   begin
      for I in Text'Range loop
         for J in Text'Range loop
            if Text (I) = Text (J) then
               pragma Assert (Id (I) >= Id (J) and then Id (J) >= Id (I));
            end if;
            pragma
              Loop_Invariant
                (for all K in 1 .. J =>
                   (Id (I) = Id (K)) = (Text (I) = Text (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                (for all J in Text'Range =>
                   (Id (K) = Id (J)) = (Text (K) = Text (J))));
      end loop;
   end Prove_Equivalent;

   procedure Classify (Text : Sequence; Id : out Numbers) is
      type Ref is access Numbers;
      procedure Free is new Ada.Unchecked_Deallocation (Numbers, Ref);
      Heads, Previous : Ref := new Numbers'(Text'Range => 0);
      function Bucket (X : Symbol) return Positive
      is (Hash (X) mod Text'Length + 1)
      with Pre => Text'Length in 1 .. 2 * Max_Length;
      Pos, Slot       : Natural;
   begin
      Id := [others => 0];
      for I in Text'Range loop
         pragma
           Loop_Invariant
             (for all B in Heads'Range =>
                Heads (B) in 0 .. I - 1
                and then (if Heads (B) > 0
                          then Bucket (Text (Heads (B))) = B));
         pragma
           Loop_Invariant
             (for all K in 1 .. I - 1 => K <= Heads (Bucket (Text (K))));
         pragma
           Loop_Invariant
             (for all K in 1 .. I - 1 =>
                Previous (K) < K
                and then (if Previous (K) > 0
                          then
                            Bucket (Text (Previous (K))) = Bucket (Text (K)))
                and then (for all J in 1 .. K - 1 =>
                            (if Bucket (Text (J)) = Bucket (Text (K))
                             then J <= Previous (K))));
         pragma
           Loop_Invariant
             (for all K in 1 .. I - 1 =>
                Id (K) in 1 .. K
                and then Text (Id (K)) = Text (K)
                and then (for all J in 1 .. Id (K) - 1 =>
                            Text (J) /= Text (K)));
         Slot := Bucket (Text (I));
         Pos := Heads (Slot);
         Previous (I) := Pos;
         while Pos > 0 and then Text (Pos) /= Text (I) loop
            pragma Loop_Variant (Decreases => Pos);
            pragma
              Loop_Invariant
                (Pos in 1 .. I - 1 and then Bucket (Text (Pos)) = Slot);
            pragma
              Loop_Invariant
                (for all J in Pos + 1 .. I - 1 => Text (J) /= Text (I));
            Pos := Previous (Pos);
         end loop;
         Id (I) := (if Pos = 0 then I else Id (Pos));
         Heads (Slot) := I;
      end loop;
      Prove_Equivalent (Text, Id);
      Free (Heads);
      Free (Previous);
   end Classify;
end Sequence_Diffs.Classes;
