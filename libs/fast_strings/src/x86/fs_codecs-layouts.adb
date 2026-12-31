package body FS_Codecs.Layouts
  with SPARK_Mode
is
   --  Store width minus one as a digit, least significant first.
   --  Constant divisors in Unpack let the prover check each digit.
   function Pack (R : Span; X : Widths) return Pattern
   with
     Pre  => R >= 2 and then (for all J in 1 .. 12 / R => X (J) <= R),
     Post =>
       Limit (Pack'Result) = R
       and then Count (Pack'Result) = 12 / R
       and then (for all J in 1 .. 12 / R => Unpack (Pack'Result) (J) = X (J))
   is
   begin
      if R = 2 then
         declare
            Id : constant Pattern :=
              (X (1) - 1)
              + 2 * (X (2) - 1)
              + 4 * (X (3) - 1)
              + 8 * (X (4) - 1)
              + 16 * (X (5) - 1)
              + 32 * (X (6) - 1);
         begin
            pragma Assert (Unpack (Id) (1) = X (1));
            pragma Assert (Unpack (Id) (2) = X (2));
            pragma Assert (Unpack (Id) (3) = X (3));
            pragma Assert (Unpack (Id) (4) = X (4));
            pragma Assert (Unpack (Id) (5) = X (5));
            pragma Assert (Unpack (Id) (6) = X (6));
            return Id;
         end;
      elsif R = 3 then
         declare
            Id : constant Pattern :=
              64
              + (X (1) - 1)
              + 3 * (X (2) - 1)
              + 9 * (X (3) - 1)
              + 27 * (X (4) - 1);
         begin
            pragma Assert (Unpack (Id) (1) = X (1));
            pragma Assert (Unpack (Id) (2) = X (2));
            pragma Assert (Unpack (Id) (3) = X (3));
            pragma Assert (Unpack (Id) (4) = X (4));
            return Id;
         end;
      else
         declare
            Id : constant Pattern :=
              145 + (X (1) - 1) + 4 * (X (2) - 1) + 16 * (X (3) - 1);
         begin
            pragma Assert (Unpack (Id) (1) = X (1));
            pragma Assert (Unpack (Id) (2) = X (2));
            pragma Assert (Unpack (Id) (3) = X (3));
            return Id;
         end;
      end if;
   end Pack;

   function Positions (Id : Pattern) return Stops is
      X : constant Widths := Unpack (Id);
      P : Stops := (others => 0);
   begin
      for J in 1 .. Count (Id) loop
         P (J) := P (J - 1) + X (J);
         pragma
           Loop_Invariant
             (P (0) = 0
                and (for all H in 1 .. J =>
                       P (H) = P (H - 1) + X (H) and P (H) <= H * Limit (Id)));
      end loop;
      return P;
   end Positions;

   --  Try six short characters, four BMP characters, then three
   --  unrestricted characters. Even on an invalid key, Gap is at most
   --  four, so the last attempt always succeeds.
   function Lookup (K : Key) return Step
   with Post => Fits (K, Lookup'Result, Positions (Lookup'Result.Id))
   is
      X  : Widths := (others => 1);
      P  : Stops := (others => 0);
      N  : Natural;
      Id : Pattern;
   begin
      for R in Span range 2 .. 4 loop
         N := 0;
         for J in 1 .. 12 / R loop
            pragma Loop_Invariant (N = J - 1 and P (0) = 0);
            pragma
              Loop_Invariant
                (for all H in 1 .. N =>
                   P (H - 1) <= 11
                   and then X (H) <= R
                   and then P (H) = P (H - 1) + X (H)
                   and then P (H) <= H * R
                   and then X (H) = Gap (K, P (H - 1)));
            X (J) := Gap (K, P (J - 1));
            exit when X (J) > R;
            P (J) := P (J - 1) + X (J);
            N := J;
         end loop;
         pragma Loop_Invariant (N = 12 / R or R < 4);
         pragma
           Loop_Invariant
             (P (0) = 0
                and (for all H in 1 .. N =>
                       P (H - 1) <= 11
                       and then X (H) <= R
                       and then P (H) = P (H - 1) + X (H)
                       and then P (H) <= H * R
                       and then X (H) = Gap (K, P (H - 1))));
         if N = 12 / R then
            Id := Pack (R, X);
            for J in 1 .. N loop
               pragma Assert (Unpack (Id) (J) = X (J));
               pragma
                 Loop_Invariant
                   (for all H in 0 .. J => P (H) = Positions (Id) (H));
            end loop;
            return (Id, P (N));
         end if;
      end loop;
      raise Program_Error;
   end Lookup;

   --  A write to one lane preserves all earlier lane reversals.
   procedure Keep (Prev, M : Bytes; P : Stops; Id : Pattern; J : Positive)
   with
     Ghost,
     Pre  =>
       J <= Count (Id)
       and then Bounded (Id, P)
       and then (for all H in 1 .. J - 1 =>
                   Reversal
                     (Prev,
                      (H - 1) * Stride (Id),
                      P (H - 1),
                      P (H),
                      Stride (Id)))
       and then (for all L in 0 .. (J - 1) * Stride (Id) - 1 =>
                   M (L) = Prev (L)),
     Post =>
       (for all H in 1 .. J - 1 =>
          Reversal (M, (H - 1) * Stride (Id), P (H - 1), P (H), Stride (Id)))
   is
      D : constant Span := Stride (Id);
   begin
      for H in 1 .. J - 1 loop
         declare
            F : constant Natural := (H - 1) * D;
         begin
            pragma Assert (F + D <= (J - 1) * D);
            pragma Assert (M (F) = Prev (F) and M (F + 1) = Prev (F + 1));
            pragma
              Assert
                (if D = 4
                   then M (F + 2) = Prev (F + 2) and M (F + 3) = Prev (F + 3));
            pragma Assert (Reversal (Prev, F, P (H - 1), P (H), D));
            pragma Assert (Reversal (M, F, P (H - 1), P (H), D));
         end;
         pragma
           Loop_Invariant
             (for all K in 1 .. H =>
                Reversal (M, (K - 1) * D, P (K - 1), P (K), D));
      end loop;
   end Keep;

   function Gather (Id : Pattern) return Bytes
   with Post => Gathers (Id, Gather'Result, Positions (Id))
   is
      P    : constant Stops := Positions (Id);
      D    : constant Span := Stride (Id);
      M    : Bytes := (others => 255);
      Prev : Bytes
      with Ghost;
   begin
      for J in 1 .. Count (Id) loop
         Prev := M;
         declare
            Base : constant Natural := (J - 1) * D;
            W    : constant Span := P (J) - P (J - 1);
         begin
            M (Base) := Unsigned_8 (P (J) - 1);
            if W >= 2 then
               M (Base + 1) := Unsigned_8 (P (J) - 2);
            end if;
            if W >= 3 then
               M (Base + 2) := Unsigned_8 (P (J) - 3);
            end if;
            if W >= 4 then
               M (Base + 3) := Unsigned_8 (P (J) - 4);
            end if;
            pragma Assert (Reversal (M, Base, P (J - 1), P (J), D));
            pragma Assert (for all L in 0 .. Base - 1 => M (L) = Prev (L));
         end;
         Keep (Prev, M, P, Id, J);
         pragma Loop_Invariant (for all L in J * D .. 15 => M (L) = 255);
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                Reversal (M, (H - 1) * D, P (H - 1), P (H), D));
      end loop;
      return M;
   end Gather;

   function Build return Decoder is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Gathers);
      Result : Decoder :=
        (Lookup => (others => (0, 6)), Gather => (others => (others => 255)));
   begin
      for K in Key loop
         Result.Lookup (K) := Lookup (K);
         pragma
           Loop_Invariant
             (for all H in 0 .. K =>
                Fits (H, Result.Lookup (H), Positions (Result.Lookup (H).Id)));
      end loop;
      for Id in Pattern loop
         Result.Gather (Id) := Gather (Id);
         pragma
           Loop_Invariant
             (for all H in 0 .. Id =>
                Gathers (H, Result.Gather (H), Positions (H)));
      end loop;
      return Result;
   end Build;

   function Offsets (K : Pack_Key; Pairs : Boolean) return Stops is
      P : Stops := (others => 0);
   begin
      for J in 1 .. Group_Length (Pairs) loop
         P (J) := P (J - 1) + Pack_Width (K, Pairs, J - 1);
         pragma
           Loop_Invariant
             (P (0) = 0
                and (for all H in 1 .. J =>
                       P (H) = P (H - 1) + Pack_Width (K, Pairs, H - 1)
                       and P (H) in H .. H * (if Pairs then 2 else 3)));
      end loop;
      return P;
   end Offsets;

   procedure Preserve_Moves (Old, M : Bytes; P : Stops; J, D : Positive)
   with
     Ghost,
     Pre  =>
       J <= 8
       and then D <= 4
       and then (for all H in 1 .. J - 1 =>
                   P (H) <= P (J - 1)
                   and Moves (Old, P (H - 1), P (H), (H - 1) * D))
       and then (for all L in 0 .. P (J - 1) - 1 => Old (L) = M (L)),
     Post =>
       (for all H in 1 .. J - 1 => Moves (M, P (H - 1), P (H), (H - 1) * D))
   is
   begin
      for H in 1 .. J - 1 loop
         declare
            A : constant Natural := P (H - 1);
            L : constant Natural := P (H);
         begin
            pragma Assert (Moves (Old, A, L, (H - 1) * D));
            pragma Assert (M (A) = Old (A));
            pragma Assert (if L - A >= 2 then M (A + 1) = Old (A + 1));
            pragma Assert (if L - A = 3 then M (A + 2) = Old (A + 2));
            pragma Assert (Moves (M, A, L, (H - 1) * D));
         end;
         pragma
           Loop_Invariant
             (for all K in 1 .. H => Moves (M, P (K - 1), P (K), (K - 1) * D));
      end loop;
   end Preserve_Moves;

   function Scatter (K : Pack_Key; Pairs : Boolean) return Bytes
   with Post => Scatters (Scatter'Result, Offsets (K, Pairs), Pairs)
   is
      M    : Bytes := (others => 255);
      P    : constant Stops := Offsets (K, Pairs);
      D    : constant Span := Spacing (Pairs);
      Prev : Bytes
      with Ghost;
   begin
      for J in 1 .. Group_Length (Pairs) loop
         declare
            A : constant Natural := P (J - 1);
            W : constant Span := P (J) - A;
            F : constant Natural := (J - 1) * D;
         begin
            Prev := M;
            M (A) := Unsigned_8 (F + (W - 1));
            if W >= 2 then
               M (A + 1) := Unsigned_8 (F + (W - 2));
            end if;
            if W = 3 then
               M (A + 2) := Unsigned_8 (F);
            end if;
            pragma Assert (Moves (M, A, P (J), F));
            pragma Assert (for all L in 0 .. A - 1 => M (L) = Prev (L));
            Preserve_Moves (Prev, M, P, J, D);
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                P (H) <= P (J) and Moves (M, P (H - 1), P (H), (H - 1) * D));
      end loop;
      return M;
   end Scatter;

   function Build (Pairs : Boolean) return Encoder is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Scatters);
      Result : Encoder :=
        (Scatter => (others => (others => 16#FF#)), Extra => (others => 0));
      N      : constant Group_Size := Group_Length (Pairs);
   begin
      for K in Pack_Key loop
         Result.Scatter (K) := Scatter (K, Pairs);
         Result.Extra (K) := Offsets (K, Pairs) (N) - N;
         pragma
           Loop_Invariant
             (for all H in 0 .. K =>
                Scatters (Result.Scatter (H), Offsets (H, Pairs), Pairs)
                and Result.Extra (H) + N = Offsets (H, Pairs) (N));
      end loop;
      return Result;
   end Build;
end FS_Codecs.Layouts;
