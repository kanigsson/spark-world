with Interfaces; use Interfaces;

package body UTF16_Pack
  with SPARK_Mode
is
   Two   : constant Encoder := Build (True);
   Three : constant Encoder := Build (False);

   --  ASCII uses a single saturated pack. All eight values fit, so
   --  saturation is the identity and successive offsets differ by one.
   function Narrow (X : Words) return Octets
   with
     Inline_Always,
     Pre  => (for all I in Words'Range => X (I) < 128),
     Post => Packed (X, 0, True, Offsets (0, True), Narrow'Result, 8)
   is
      T : constant Octets := Store (Pack (X, X));
      P : constant Stops := Offsets (0, True)
      with Ghost;
   begin
      for J in 1 .. 8 loop
         pragma Assert (Pack_Width (0, True, J - 1) = 1);
         pragma Assert (P (J) = J);
         pragma Assert (Character'Pos (T (J)) = Code (X, J - 1));
         pragma Assert (Emitted (T, J - 1, J, Code (X, J - 1)));
      end loop;
      return T;
   end Narrow;

   function Zip (Y, H : Words; F : Natural) return Words
   with
     Inline_Always,
     Pre  => F in 0 | 4,
     Post =>
       (for all J in 0 .. 3 =>
          Zip'Result (2 * J) = Y (F + J)
          and Zip'Result (2 * J + 1) = H (F + J))
   is
   begin
      if F = 0 then
         return In_Register (Zip_Low (Y, H));
      else
         return In_Register (Zip_High (Y, H));
      end if;
   end Zip;

   --  Bring the lead of each triple next to its two remaining bytes.
   function Interleave
     (X : Words; Y : Bytes; H : Words; F : Natural) return Bytes
   with
     Inline_Always,
     Pre  =>
       F in 0 | 4
       and then (for all I in Words'Range =>
                   Natural (Y (2 * I)) = Digit (Code (X, I), 0)
                   and Natural (Y (2 * I + 1)) = Digit (Code (X, I), 1)
                   and Natural (H (I)) = Digit (Code (X, I), 2)),
     Post => Reversed (X, Interleave'Result, F, False)
   is
      Z : constant Bytes := B (Zip (W (Y), H, F));
   begin
      for J in 0 .. 3 loop
         pragma Assert (Word_At (Z, 2 * J) = Word_At (Y, F + J));
         pragma Assert (Word_At (Z, 2 * J + 1) = H (F + J));
         pragma
           Assert
             (Z (4 * J) = Y (2 * (F + J))
                and Z (4 * J + 1) = Y (2 * (F + J) + 1));
         pragma Assert (Natural (Z (4 * J + 2)) = Digit (Code (X, F + J), 2));
      end loop;
      return Z;
   end Interleave;

   procedure Copy_Byte
     (Y : Bytes; M, Z : Unsigned_8; C : Character; I : Natural)
   with
     Ghost,
     Pre  =>
       I < 16
       and then M = Unsigned_8 (I)
       and then Z = (if M >= 128 then 0 else Y (Natural (M) mod 16))
       and then Character'Pos (C) = Natural (Z),
     Post => Character'Pos (C) = Natural (Y (I))
   is
   begin
      pragma Assert (Natural (M) mod 16 = I);
   end Copy_Byte;

   procedure Lane_Result
     (X       : Words;
      Y, M, Z : Bytes;
      T       : Octets;
      F, J    : Natural;
      Pairs   : Boolean;
      A, L    : Natural)
   with
     Ghost,
     Pre  =>
       Reversed (X, Y, F, Pairs)
       and then J < Group_Length (Pairs)
       and then Moves (M, A, L, J * Spacing (Pairs))
       and then L - A = Width (Code (X, F + J))
       and then BMP (Code (X, F + J))
       and then (for all I in Lane =>
                   Z (I)
                   = (if M (I) >= 128 then 0 else Y (Natural (M (I)) mod 16))
                   and Character'Pos (T (I + 1)) = Natural (Z (I))),
     Post => Emitted (T, A, L, Code (X, F + J))
   is
      Base : constant Natural := J * Spacing (Pairs);
      V    : constant Unit_Value := Code (X, F + J);
   begin
      pragma Assert (Natural (Y (Base)) = Digit (V, 0));
      pragma Assert (if V >= 128 then Natural (Y (Base + 1)) = Digit (V, 1));
      pragma
        Assert
          (if V >= 2048
             then not Pairs and then Natural (Y (Base + 2)) = Digit (V, 2));
      Copy_Byte (Y, M (L - 1), Z (L - 1), T (L), Base);
      if V >= 128 then
         Copy_Byte (Y, M (L - 2), Z (L - 2), T (L - 1), Base + 1);
      end if;
      if V >= 2048 then
         Copy_Byte (Y, M (A), Z (A), T (A + 1), Base + 2);
      end if;
   end Lane_Result;

   function Compact
     (X : Words; Y, M : Bytes; F : Natural; Pairs : Boolean; K : Pack_Key)
      return Octets
   with
     Inline_Always,
     Pre  =>
       Reversed (X, Y, F, Pairs)
       and then Matches (X, K, F, Pairs)
       and then Scatters (M, Offsets (K, Pairs), Pairs)
       and then (for all I in Words'Range => BMP (Code (X, I))),
     Post =>
       Packed
         (X,
          F,
          Pairs,
          Offsets (K, Pairs),
          Compact'Result,
          Offsets (K, Pairs) (Group_Length (Pairs)))
   is
      Z : constant Bytes := Shuffle (Y, M);
      T : constant Octets := Store (Z);
      P : constant Stops := Offsets (K, Pairs)
      with Ghost;
   begin
      for J in reverse 1 .. Group_Length (Pairs) loop
         pragma
           Loop_Invariant
             (for all H in J .. Group_Length (Pairs) =>
                P (H) <= P (Group_Length (Pairs)));
      end loop;
      for J in 1 .. Group_Length (Pairs) loop
         Lane_Result (X, Y, M, Z, T, F, J - 1, Pairs, P (J - 1), P (J));
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                Emitted (T, P (H - 1), P (H), Code (X, F + (H - 1))));
      end loop;
      return T;
   end Compact;

   procedure Encode_Group
     (X              : Words;
      Head, Tail     : out Octets;
      Kind           : out Form;
      Extra1, Extra2 : out Extra_Count;
      K1, K2         : out Pack_Key)
   is
      Multi, Triple : Words;
      Y             : Bytes;
      H             : Words;
   begin
      Tail := (others => ASCII.NUL);
      Extra2 := 0;
      K2 := 0;
      --  A surrogate sends the group straight to the scalar path.
      --  The long ASCII prefix has already been handled by the caller.
      if not Ordinary (X) then
         Head := Tail;
         Kind := Scalar;
         Extra1 := 0;
         K1 := 0;
         return;
      end if;
      Multi := Flags (X, 127);
      if Empty (Multi) then
         Head := Narrow (X);
         Kind := One_Group;
         Extra1 := 0;
         K1 := 0;
         return;
      end if;
      Triple := Flags (X, 2047);
      Y := Last_Two (X, Multi, Triple);
      if Empty (Triple) then
         K1 := Short_Key (X, Multi);
         Head := Compact (X, Y, Two.Scatter (K1), 0, True, K1);
         Kind := One_Group;
         Extra1 := Two.Extra (K1);
      else
         H := In_Register (Leads (X));
         Long_Keys (X, Multi, Triple, K1, K2);
         Kind := Two_Groups;
         Extra1 := Three.Extra (K1);
         Extra2 := Three.Extra (K2);
         Head :=
           Compact
             (X, Interleave (X, Y, H, 0), Three.Scatter (K1), 0, False, K1);
         Tail :=
           Compact
             (X, Interleave (X, Y, H, 4), Three.Scatter (K2), 4, False, K2);
      end if;
   end Encode_Group;
end UTF16_Pack;
