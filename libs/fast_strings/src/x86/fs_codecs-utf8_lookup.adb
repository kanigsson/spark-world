with Interfaces; use Interfaces;

package body FS_Codecs.UTF8_Lookup
  with SPARK_Mode
is
   procedure Lemma_Lookup (A, B, C, D : Octet) is
   begin
      null;
   end Lemma_Lookup;

   --  Word shifts mix adjacent bytes. Masking off the upper nibble
   --  gives the independent byte shifts needed for the table indices.
   function Upper (X : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => Upper'Result (I) = Hi (X (I)))
   is
      R : constant Bytes := B (Right (W (X), 4)) and Nibble;
   begin
      for I in Lane loop
         pragma Assert (R (I) = Hi (X (I)));
      end loop;
      return R;
   end Upper;

   function Flags (C, D : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => Flags'Result (I) = Lookup (C (I), D (I)))
   is
   begin
      return
        (Shuffle (High_Lead, Upper (C))
         and Shuffle (Low_Lead, C and Nibble)
         and Shuffle (High_Next, Upper (D)));
   end Flags;

   --  The high bit survives unsigned saturating subtraction exactly
   --  for B >= E0 or A >= F0. Saturation prevents underflow setting it.
   function Required (A, B : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => Required'Result (I) = Due (A (I), B (I)))
   is
   begin
      return
        ((Saturating_Sub (B, (others => 16#60#))
          or Saturating_Sub (A, (others => 16#70#)))
         and Bytes'(others => 128));
   end Required;

   procedure Check_Half (Prev, X, P1, P2, P3, R : Bytes) is
   begin
      for I in Lane loop
         pragma
           Loop_Invariant
             (for all J in Lane =>
                (if J < I then (R (J) = 0) = Valid_Lane (Prev, X, J)));
         Lemma_Lookup (P3 (I), P2 (I), P1 (I), X (I));
         pragma
           Assert
             ((R (I) = 0) = (Lookup (P1 (I), X (I)) = Due (P3 (I), P2 (I))));
         pragma Assert ((R (I) = 0) = Valid_Lane (Prev, X, I));
      end loop;
   end Check_Half;

   function Errors (Prev, X : Bytes) return Bytes is
      P1 : constant Bytes := Previous (X, Prev, 1);
      P2 : constant Bytes := Previous (X, Prev, 2);
      P3 : constant Bytes := Previous (X, Prev, 3);
      R  : constant Bytes := Flags (P1, X) xor Required (P3, P2);
   begin
      Check_Half (Prev, X, P1, P2, P3, R);
      return R;
   end Errors;
end FS_Codecs.UTF8_Lookup;
