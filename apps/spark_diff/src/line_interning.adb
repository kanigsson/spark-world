with Interfaces;
with Ada.Unchecked_Deallocation;

package body Line_Interning
  with SPARK_Mode
is
   use type Interfaces.Unsigned_32;
   function Fingerprint (S : String; N : Natural) return Interfaces.Unsigned_32
   is (if N = 0
       then 2_166_136_261
       else
         (Fingerprint (S, N - 1)
          xor Interfaces.Unsigned_32 (Character'Pos (S (N))))
         * 16_777_619)
   with
     Ghost,
     Pre                => S'First = 1 and then N <= S'Length,
     Subprogram_Variant => (Decreases => N);

   function Hash (S : String) return Natural
   with
     Pre  => S'First = 1 and then S'Last = S'Length,
     Post => Hash'Result = Natural (Fingerprint (S, S'Length) mod 2**30)
   is
      H : Interfaces.Unsigned_32 := 2_166_136_261;
   begin
      for I in S'Range loop
         H :=
           (H xor Interfaces.Unsigned_32 (Character'Pos (S (I)))) * 16_777_619;
         pragma Loop_Invariant (H = Fingerprint (S, I));
      end loop;
      return Natural (H mod 2**30);
   end Hash;

   procedure Equal_Hashes (X, Y : String)
   with
     Ghost,
     Pre  =>
       X'First = 1
       and then Y'First = 1
       and then X'Last = X'Length
       and then Y'Last = Y'Length
       and then X = Y,
     Post => Hash (X) = Hash (Y)
   is
   begin
      for I in 0 .. X'Length loop
         pragma Assert (Fingerprint (X, I) = Fingerprint (Y, I));
         pragma Loop_Invariant (Fingerprint (X, I) = Fingerprint (Y, I));
      end loop;
   end Equal_Hashes;

   function Normalize (Text : String) return String is
   begin
      return R : constant String (1 .. Text'Length) := Text;
   end Normalize;

   procedure Prove_Equivalent
     (Old, New_Text : String; A, B : Boundaries; Id : Sequence)
   with
     Ghost,
     Pre  =>
       Indexed (Old, A)
       and then Indexed (New_Text, B)
       and then Id'First = 1
       and then Id'Last = (A'Last + B'Last)
       and then (for all K in Id'Range =>
                   Id (K) in 1 .. K
                   and then Key (Old, New_Text, A, B, Id (K))
                            = Key (Old, New_Text, A, B, K)
                   and then (for all J in 1 .. Id (K) - 1 =>
                               Key (Old, New_Text, A, B, J)
                               /= Key (Old, New_Text, A, B, K))),
     Post => Equivalent (Old, New_Text, A, B, Id)
   is
      procedure Prove_Row (I : Positive)
      with
        Ghost,
        Pre  =>
          I in Id'Range
          and then Indexed (Old, A)
          and then Indexed (New_Text, B)
          and then Id'First = 1
          and then Id'Last = (A'Last + B'Last)
          and then (for all K in Id'Range =>
                      Id (K) in 1 .. K
                      and then Key (Old, New_Text, A, B, Id (K))
                               = Key (Old, New_Text, A, B, K)
                      and then (for all J in 1 .. Id (K) - 1 =>
                                  Key (Old, New_Text, A, B, J)
                                  /= Key (Old, New_Text, A, B, K))),
        Post =>
          (for all J in Id'Range =>
             (Id (I) = Id (J))
             = (Key (Old, New_Text, A, B, I) = Key (Old, New_Text, A, B, J)))
      is
      begin
         for J in Id'Range loop
            if Key (Old, New_Text, A, B, I) = Key (Old, New_Text, A, B, J) then
               pragma Assert (Id (I) >= Id (J) and then Id (J) >= Id (I));
            elsif Id (I) = Id (J) then
               pragma
                 Assert
                   (Key (Old, New_Text, A, B, Id (I))
                      = Key (Old, New_Text, A, B, I));
               pragma
                 Assert
                   (Key (Old, New_Text, A, B, Id (J))
                      = Key (Old, New_Text, A, B, J));
               pragma
                 Assert
                   (Key (Old, New_Text, A, B, I)
                      = Key (Old, New_Text, A, B, J));
            end if;
            pragma
              Assert
                ((Id (I) = Id (J))
                   = (Key (Old, New_Text, A, B, I)
                      = Key (Old, New_Text, A, B, J)));
            pragma
              Loop_Invariant
                (for all K in 1 .. J =>
                   (Id (I) = Id (K))
                   = (Key (Old, New_Text, A, B, I)
                      = Key (Old, New_Text, A, B, K)));
         end loop;
      end Prove_Row;
   begin
      for I in Id'Range loop
         Prove_Row (I);
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                (for all J in Id'Range =>
                   (Id (K) = Id (J))
                   = (Key (Old, New_Text, A, B, K)
                      = Key (Old, New_Text, A, B, J))));
      end loop;
   end Prove_Equivalent;

   procedure Intern
     (Old, New_Text : String;
      A, B          : Boundaries;
      Names         : out Sequence;
      Bucket_Limit  : Positive := 65_521)
   is
      Id       : Sequence renames Names;
      N        : constant Natural := A'Last + B'Last;
      Capacity : constant Positive :=
        Natural'Max (1, Natural'Min (N, Bucket_Limit));
      type Sequence_Ref is access Sequence;
      procedure Free is new
        Ada.Unchecked_Deallocation (Sequence, Sequence_Ref);
      Heads    : Sequence_Ref := new Sequence'(1 .. Capacity => 0);
      Previous : Sequence_Ref := new Sequence'(Names'Range => 0);
      function Text (I : Positive) return String
      is (Key (Old, New_Text, A, B, I))
      with
        Pre  =>
          Indexed (Old, A) and then Indexed (New_Text, B) and then I <= N,
        Post =>
          Text'Result'First = 1 and then Text'Result'Last in 1 .. Max_Bytes;
      function Bucket (X : String) return Positive
      is (Hash (X) mod Capacity + 1)
      with
        Pre  =>
          Capacity <= 2 * Max_Bytes
          and then X'First = 1
          and then X'Last = X'Length,
        Post => Bucket'Result in 1 .. Capacity;
      procedure Different (I, J : Positive)
      with
        Ghost,
        Pre  =>
          Indexed (Old, A)
          and then Indexed (New_Text, B)
          and then I <= N
          and then J <= N
          and then Bucket (Text (I)) /= Bucket (Text (J)),
        Post => Text (I) /= Text (J)
      is
      begin
         if Text (I) = Text (J) then
            pragma Assert (Text (I)'First = Text (J)'First);
            pragma Assert (Text (I)'Length = Text (J)'Length);
            pragma Assert (Text (I)'Last = Text (J)'Last);
            Equal_Hashes (Text (I), Text (J));
         end if;
      end Different;

      procedure Exclude_Buckets
        (First : Positive; Stop : Natural; I : Positive)
      with
        Ghost,
        Pre  =>
          Indexed (Old, A)
          and then Indexed (New_Text, B)
          and then I <= N
          and then Stop < I
          and then First <= I
          and then (for all J in First .. Stop =>
                      Bucket (Text (J)) /= Bucket (Text (I))),
        Post => (for all J in First .. Stop => Text (J) /= Text (I))
      is
      begin
         for J in First .. Stop loop
            Different (J, I);
            pragma
              Loop_Invariant (for all K in First .. J => Text (K) /= Text (I));
         end loop;
      end Exclude_Buckets;

      procedure Transfer_Minimum (P, I : Positive)
      with
        Ghost,
        Pre  =>
          Indexed (Old, A)
          and then Indexed (New_Text, B)
          and then Id'First = 1
          and then Id'Last = N
          and then P <= N
          and then I <= N
          and then Id (P) in 1 .. P
          and then Text (P) = Text (I)
          and then Text (Id (P)) = Text (P)
          and then (for all J in 1 .. Id (P) - 1 => Text (J) /= Text (P)),
        Post =>
          Text (Id (P)) = Text (I)
          and then (for all J in 1 .. Id (P) - 1 => Text (J) /= Text (I))
      is
      begin
         for J in 1 .. Id (P) - 1 loop
            pragma Assert (Text (J) /= Text (I));
            pragma
              Loop_Invariant (for all K in 1 .. J => Text (K) /= Text (I));
         end loop;
      end Transfer_Minimum;
      procedure Assign (I, R : Positive)
      with
        Pre  =>
          Indexed (Old, A)
          and then Indexed (New_Text, B)
          and then Id'First = 1
          and then Id'Last = N
          and then I <= N
          and then R <= I
          and then Text (R) = Text (I)
          and then (for all J in 1 .. R - 1 => Text (J) /= Text (I))
          and then (for all K in 1 .. I - 1 =>
                      Id (K) in 1 .. K
                      and then Text (Id (K)) = Text (K)
                      and then (for all J in 1 .. Id (K) - 1 =>
                                  Text (J) /= Text (K))),
        Post =>
          (for all K in 1 .. I =>
             Id (K) in 1 .. K
             and then Text (Id (K)) = Text (K)
             and then (for all J in 1 .. Id (K) - 1 => Text (J) /= Text (K)))
          and then (for all K in Id'Range =>
                      (if K /= I then Id (K) = Id'Old (K)))
      is
      begin
         Id (I) := R;
      end Assign;

      procedure Export_Canonical
      with
        Ghost,
        Pre  =>
          Indexed (Old, A)
          and then Indexed (New_Text, B)
          and then Id'First = 1
          and then Id'Last = N
          and then (for all K in Id'Range =>
                      Id (K) in 1 .. K
                      and then Text (Id (K)) = Text (K)
                      and then (for all J in 1 .. Id (K) - 1 =>
                                  Text (J) /= Text (K))),
        Post =>
          (for all K in Id'Range =>
             Id (K) in 1 .. K
             and then Key (Old, New_Text, A, B, Id (K))
                      = Key (Old, New_Text, A, B, K)
             and then (for all J in 1 .. Id (K) - 1 =>
                         Key (Old, New_Text, A, B, J)
                         /= Key (Old, New_Text, A, B, K)))
      is
      begin
         for K in Id'Range loop
            pragma Assert (Text (K) = Key (Old, New_Text, A, B, K));
            for J in 1 .. Id (K) - 1 loop
               pragma Assert (Text (J) = Key (Old, New_Text, A, B, J));
               pragma
                 Loop_Invariant
                   (for all L in 1 .. J =>
                      Key (Old, New_Text, A, B, L)
                      /= Key (Old, New_Text, A, B, K));
            end loop;
            pragma
              Loop_Invariant
                (for all L in 1 .. K =>
                   Id (L) in 1 .. L
                   and then Key (Old, New_Text, A, B, Id (L))
                            = Key (Old, New_Text, A, B, L)
                   and then (for all J in 1 .. Id (L) - 1 =>
                               Key (Old, New_Text, A, B, J)
                               /= Key (Old, New_Text, A, B, L)));
         end loop;
      end Export_Canonical;

      Pos, Slot : Natural;
   begin
      Id := [others => 0];
      for I in Id'Range loop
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
         Exclude_Buckets (Pos + 1, I - 1, I);
         while Pos > 0 and then Text (Pos) /= Text (I) loop
            pragma Loop_Variant (Decreases => Pos);
            pragma
              Loop_Invariant
                (Pos in 1 .. I - 1 and then Bucket (Text (Pos)) = Slot);
            pragma
              Loop_Invariant
                (for all J in Pos + 1 .. I - 1 => Text (J) /= Text (I));
            Exclude_Buckets (Previous (Pos) + 1, Pos - 1, I);
            Pos := Previous (Pos);
         end loop;
         if Pos > 0 then
            Transfer_Minimum (Pos, I);
         end if;
         Assign (I, (if Pos = 0 then I else Id (Pos)));
         Heads (Slot) := I;

      end loop;
      Export_Canonical;
      Prove_Equivalent (Old, New_Text, A, B, Id);
      Free (Previous);
      Free (Heads);
   end Intern;
end Line_Interning;
