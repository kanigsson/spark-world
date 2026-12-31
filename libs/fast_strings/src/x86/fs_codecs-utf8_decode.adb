with FS_Codecs.Tables;      use FS_Codecs.Tables;
with FS_Codecs.UTF8_Groups; use FS_Codecs.UTF8_Groups;
with FS_Codecs.Layouts;     use FS_Codecs.Layouts;
with Interfaces;            use Interfaces;

package body FS_Codecs.UTF8_Decode
  with SPARK_Mode
is
   function Widen (X : Bytes) return Units
   with Inline_Always, Post => Output (X, Widen'Result, Singles, Singles, 8)
   is
      Y : constant Bytes :=
        Shuffle
          (X,
           (0      => 0,
            2      => 1,
            4      => 2,
            6      => 3,
            8      => 4,
            10     => 5,
            12     => 6,
            14     => 7,
            others => 255));
      T : constant Units := Store (Y);
   begin
      for J in 1 .. 8 loop
         pragma Assert (Word_At (Y, J - 1) = Unsigned_16 (X (J - 1)));
         pragma Assert (Wide_Character'Pos (T (J)) = Integer (X (J - 1)));
         pragma Assert (Produced (X, T, J - 1, J, J - 1, J));
      end loop;
      return T;
   end Widen;

   --  Insert a third byte above the packed twelve low bits.
   procedure Fuse (A, B, C : Octet)
   with
     Ghost,
     Post =>
       Natural (Pair (A, B)) < 4096
       and then Natural (Pair (A, B) or Shift_Left (Unsigned_16 (C), 12))
                = Natural (Pair (A, B)) + (Natural (Pair (C, 0)) mod 16) * 4096
   is
   begin
      null;
   end Fuse;

   procedure Short_Word (X : Bytes; A, L, V : Natural)
   with
     Ghost,
     Pre  =>
       L <= 16
       and then L - A in 1 .. 2
       and then V = Natural (Pair (Rev (X, A, L, 0), Rev (X, A, L, 1))),
     Post => V = BMP (X, A, L)
   is
   begin
      pragma Assert (Part (X, A, L, 2) = 0);
   end Short_Word;

   procedure Full_Word (X : Bytes; A, L, V : Natural)
   with
     Ghost,
     Pre  =>
       L <= 16
       and then L - A in 1 .. 3
       and then V
                = Natural
                    (Pair (Rev (X, A, L, 0), Rev (X, A, L, 1))
                     or Shift_Left (Unsigned_16 (Rev (X, A, L, 2)), 12)),
     Post => V = BMP (X, A, L)
   is
   begin
      Fuse (Rev (X, A, L, 0), Rev (X, A, L, 1), Rev (X, A, L, 2));
   end Full_Word;

   function Halves (Y : Bytes) return Units
   with
     Inline_Always,
     Post =>
       (for all J in Units'Range =>
          Wide_Character'Pos (Halves'Result (J))
          = Natural (Pair (Y (2 * J - 2), Y (2 * J - 1))))
   is
      Z : constant Bytes := Combine (Y);
   begin
      return Store (Z);
   end Halves;

   function Join (L, H : Bytes) return Units
   with
     Inline_Always,
     Post =>
       (for all J in Words'Range =>
          Wide_Character'Pos (Join'Result (J + 1))
          = Natural (Word_At (L, J) or Shift_Left (Word_At (H, J), 12)))
   is
      Z : constant Bytes := L or B (Left (W (H), 12));
   begin
      pragma
        Assert
          (for all J in Words'Range =>
             Word_At (Z, J)
             = (Word_At (L, J) or Shift_Left (Word_At (H, J), 12)));
      return Store (Z);
   end Join;

   function Fixed_Pairs (X : Bytes) return Units
   with
     Inline_Always,
     Post => Output (X, Fixed_Pairs'Result, Pairs, Singles, 8)
   is
      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Pair);
      Y : constant Bytes :=
        Shuffle (X, (1, 0, 3, 2, 5, 4, 7, 6, 9, 8, 11, 10, 13, 12, 15, 14));
      T : constant Units := Halves (Y);
   begin
      for J in 1 .. 8 loop
         pragma
           Assert
             (Y (2 * J - 2) = X (2 * J - 1) and Y (2 * J - 1) = X (2 * J - 2));
         pragma
           Assert
             (Wide_Character'Pos (T (J))
                = Natural (Pair (X (2 * J - 1), X (2 * J - 2))));
         Short_Word (X, 2 * J - 2, 2 * J, Wide_Character'Pos (T (J)));
         pragma Assert (Produced (X, T, 2 * J - 2, 2 * J, J - 1, J));
      end loop;
      return T;
   end Fixed_Pairs;

   function Fixed_Triples (X : Bytes) return Units
   with
     Inline_Always,
     Post => Output (X, Fixed_Triples'Result, Triples, Singles, 5)
   is
      Y : constant Bytes :=
        Shuffle (X, (2, 1, 5, 4, 8, 7, 11, 10, 14, 13, others => 255));
      H : constant Bytes :=
        Shuffle (X, (0 => 0, 2 => 3, 4 => 6, 6 => 9, 8 => 12, others => 255));
      L : constant Bytes := Combine (Y);
      T : constant Units := Join (L, H);
   begin
      for J in 1 .. 5 loop

         pragma
           Assert (Word_At (L, J - 1) = Pair (X (3 * J - 1), X (3 * J - 2)));
         pragma Assert (Word_At (H, J - 1) = Unsigned_16 (X (3 * J - 3)));
         Full_Word (X, 3 * J - 3, 3 * J, Wide_Character'Pos (T (J)));
         pragma Assert (Produced (X, T, 3 * J - 3, 3 * J, J - 1, J));
      end loop;
      return T;
   end Fixed_Triples;

   function Reversed (X, Y : Bytes; Id : Pattern; P : Stops) return Boolean
   is (Bounded (Id, P)
       and then (for all J in 1 .. Count (Id) =>
                   (declare
                      F : constant Natural := (J - 1) * Stride (Id);
                      A : constant Natural := P (J - 1);
                      B : constant Natural := P (J);
                    begin
                      Y (F) = Rev (X, A, B, 0)
                      and then Y (F + 1) = Rev (X, A, B, 1)
                      and then (if Stride (Id) = 4
                                then
                                  Y (F + 2) = Rev (X, A, B, 2)
                                  and Y (F + 3) = Rev (X, A, B, 3)))))
   with Ghost;

   procedure Select_Byte (X : Bytes; M, Y : Octet; A, L, J : Natural)
   with
     Ghost,
     Pre  =>
       L <= 16
       and then A < L
       and then M = (if J < L - A then Octet (L - 1 - J) else 255)
       and then Y = (if M >= 128 then 0 else X (Natural (M) mod 16)),
     Post => Y = Rev (X, A, L, J)
   is
   begin
      if J < L - A then
         pragma Assert (Natural (M) = L - 1 - J);
         pragma Assert (Natural (M) mod 16 = L - 1 - J);
      end if;
   end Select_Byte;

   function Reverse_Group (X, M : Bytes; Id : Pattern) return Bytes
   with
     Inline_Always,
     Pre  => Gathers (Id, M, Positions (Id)),
     Post => Reversed (X, Reverse_Group'Result, Id, Positions (Id))
   is
      P : constant Stops := Positions (Id)
      with Ghost;
      Y : constant Bytes := Shuffle (X, M);
   begin
      for J in 1 .. Count (Id) loop
         declare
            F : constant Natural := (J - 1) * Stride (Id)
            with Ghost;
            A : constant Natural := P (J - 1)
            with Ghost;
            L : constant Natural := P (J)
            with Ghost;
         begin
            pragma Assert (Reversal (M, F, A, L, Stride (Id)));
            Select_Byte (X, M (F), Y (F), A, L, 0);
            Select_Byte (X, M (F + 1), Y (F + 1), A, L, 1);
            if Stride (Id) = 4 then
               Select_Byte (X, M (F + 2), Y (F + 2), A, L, 2);
               Select_Byte (X, M (F + 3), Y (F + 3), A, L, 3);
            end if;
            pragma Assert (Y (F) = Rev (X, A, L, 0));
            pragma Assert (Y (F + 1) = Rev (X, A, L, 1));
            pragma
              Assert
                (if Stride (Id) = 4
                   then
                     Y (F + 2) = Rev (X, A, L, 2)
                     and Y (F + 3) = Rev (X, A, L, 3));
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                (declare
                   F : constant Natural := (H - 1) * Stride (Id);
                   A : constant Natural := P (H - 1);
                   L : constant Natural := P (H);
                 begin
                   Y (F) = Rev (X, A, L, 0)
                   and then Y (F + 1) = Rev (X, A, L, 1)
                   and then (if Stride (Id) = 4
                             then
                               Y (F + 2) = Rev (X, A, L, 2)
                               and Y (F + 3) = Rev (X, A, L, 3))));
      end loop;
      return Y;
   end Reverse_Group;

   function Small (X, Y : Bytes; Id : Pattern) return Units
   with
     Inline_Always,
     Pre  => Id < 145 and then Reversed (X, Y, Id, Positions (Id)),
     Post => Output (X, Small'Result, Positions (Id), Singles, Count (Id))
   is
      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Pair);
      P    : constant Stops := Positions (Id)
      with Ghost;
      Z    : constant Bytes := (if Id >= 64 then Combine (Y) else Zero);
      U, H : Bytes;
      T    : Units;
   begin
      if Id < 64 then
         T := Halves (Y);
      else
         U := Shuffle (Z, (0, 1, 4, 5, 8, 9, 12, 13, others => 255));
         H := Shuffle (Y, (0 => 2, 2 => 6, 4 => 10, 6 => 14, others => 255));
         T := Join (U, H);
         for J in 0 .. 3 loop
            pragma Assert (Word_At (U, J) = Word_At (Z, 2 * J));
            pragma Assert (Word_At (H, J) = Unsigned_16 (Y (4 * J + 2)));
            pragma
              Assert
                (Wide_Character'Pos (T (J + 1))
                   = Natural
                       (Word_At (Z, 2 * J)
                        or Shift_Left (Unsigned_16 (Y (4 * J + 2)), 12)));
         end loop;
      end if;
      for J in 1 .. Count (Id) loop
         declare
            A : constant Natural := P (J - 1)
            with Ghost;
            L : constant Natural := P (J)
            with Ghost;
         begin
            if Id >= 64 then
               pragma
                 Assert
                   (Word_At (Z, 2 * (J - 1))
                      = Pair (Rev (X, A, L, 0), Rev (X, A, L, 1)));
               pragma Assert (Y (4 * (J - 1) + 2) = Rev (X, A, L, 2));
               pragma
                 Assert
                   (Wide_Character'Pos (T (J))
                      = Natural
                          (Word_At (Z, 2 * (J - 1))
                           or Shift_Left
                                (Unsigned_16 (Y (4 * (J - 1) + 2)), 12)));
               Full_Word (X, A, L, Wide_Character'Pos (T (J)));
            else
               pragma
                 Assert
                   (Y (2 * J - 2) = Rev (X, A, L, 0)
                      and Y (2 * J - 1) = Rev (X, A, L, 1));
               Short_Word (X, A, L, Wide_Character'Pos (T (J)));
            end if;
            pragma Assert (Wide_Character'Pos (T (J)) = BMP (X, A, L));
            pragma Assert (Produced (X, T, A, L, J - 1, J));
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                Produced (X, T, P (H - 1), P (H), H - 1, H));
      end loop;
      return T;
   end Small;

   --  Consume two combined words per character. A nonzero fourth
   --  gathered byte identifies a supplementary scalar on valid input.
   procedure Large
     (X, Y : Bytes;
      Id   : Pattern;
      T    : out Units;
      Made : out Positive;
      Q    : out Stops)
   with
     Inline_Always,
     Pre  => Id >= 145 and then Reversed (X, Y, Id, Positions (Id)),
     Post => Output (X, T, Positions (Id), Q, 3) and Made = Q (3)
   is
      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Pair);
      P     : constant Stops := Positions (Id)
      with Ghost;
      Parts : constant Units := Halves (Y);
      N     : Natural := 0;
   begin
      T := (others => Wide_Character'First);
      Q := (others => 0);
      for J in 0 .. 2 loop
         declare
            Lo : constant Natural :=
              Wide_Character'Pos (Parts (2 * J + 1)) mod 4096;
            Hi : constant Natural := Wide_Character'Pos (Parts (2 * J + 2));
         begin
            pragma
              Assert
                (Y (4 * J) = Rev (X, P (J), P (J + 1), 0)
                   and Y (4 * J + 1) = Rev (X, P (J), P (J + 1), 1));
            pragma
              Assert
                (Y (4 * J + 2) = Rev (X, P (J), P (J + 1), 2)
                   and Y (4 * J + 3) = Rev (X, P (J), P (J + 1), 3));
            pragma Assert (Hi = Natural (Pair (Y (4 * J + 2), Y (4 * J + 3))));
            pragma
              Assert (Lo = Natural (Pair (Y (4 * J), Y (4 * J + 1))) mod 4096);
            Fuse (Y (4 * J), Y (4 * J + 1), 0);
            pragma Assert (Lo = Part (X, P (J), P (J + 1), 0));
            pragma Assert (Hi = Part (X, P (J), P (J + 1), 2));
            if Y (4 * J + 3) = 0 then
               T (N + 1) := Wide_Character'Val ((Hi mod 16) * 4096 + Lo);
               N := N + 1;
            else
               T (N + 1) :=
                 Wide_Character'Val (16#D7C0# + (Hi mod 512) * 4 + Lo / 1024);
               T (N + 2) := Wide_Character'Val (16#DC00# + Lo mod 1024);
               N := N + 2;
            end if;
            Q (J + 1) := N;
            pragma Assert (Produced (X, T, P (J), P (J + 1), Q (J), N));
         end;
      end loop;
      Made := N;
   end Large;

   procedure Save
     (T    : in out Wide_String;
      O    : Natural;
      L    : Positive;
      Data : Units;
      Made : Positive)
   with
     Inline_Always,
     Pre  => T'Length - O >= L and Made <= L and Made <= 8,
     Post =>
       T (T'First .. T'First - 1 + O) = T'Old (T'First .. T'First - 1 + O)
       and then T (T'First + O .. T'First + O + (Made - 1)) = Data (1 .. Made)
   is
      K : constant Positive := T'First + O;
   begin
      if L >= 8 then
         T (K .. K + 7) := Data;
      else
         T (K .. K + (Made - 1)) := Data (1 .. Made);
      end if;
   end Save;

   procedure Convert
     (S           : String;
      I           : Natural;
      T           : in out Wide_String;
      O           : Natural;
      X           : Bytes;
      L           : Positive;
      M           : Unsigned_16;
      Taken, Made : out Positive)
   is
      P     : Stops
      with Ghost;
      Q     : Stops := Singles;
      N     : Group_Size
      with Ghost;
      Real  : Positive
      with Ghost;
      Data  : Units;
      Old_T : constant Wide_String := T
      with Ghost;
   begin
      --  P and Q record input and output offsets. Each implementation
      --  proves the same segment and word predicates for Trim.
      Uniform (X, M);
      if (M and 255) = 255 then
         Data := Widen (X);
         P := Singles;
         Taken := 8;
         Made := 8;
         N := 8;
         pragma Assert (Output (X, Data, P, Q, N));
      --  Seven pairs followed by a triple share this end mask with
      --  eight pairs. Signed bytes below E0 are exactly 80..DF. Test
      --  lane 14 through the mask so GCC need not spill X to extract it.
      elsif M = 16#2AAA#
        and then (Unsigned_16 (Mask (Greater ((others => 16#E0#), X)))
                  and Shift_Left (1, 14))
                 /= 0
      then
         pragma Assert (X (14) in 16#80# .. 16#DF#);
         Data := Fixed_Pairs (X);
         P := Pairs;
         Taken := 16;
         Made := 8;
         N := 8;
      elsif M = 16#4924# then
         Data := Fixed_Triples (X);
         P := Triples;
         Taken := 15;
         Made := 5;
         N := 5;
      else
         declare
            Row : constant Step := Decode.Lookup (Natural (M and 4095));
            Id  : constant Pattern := Row.Id;
            Y   : constant Bytes := Reverse_Group (X, Decode.Gather (Id), Id);
         begin
            N := Count (Id);
            P := Positions (Id);
            Split (X, M, Row, P);
            Taken := Row.Count;
            if Id < 145 then
               Data := Small (X, Y, Id);
               Made := Count (Id);
            else
               Large (X, Y, Id, Data, Made, Q);
            end if;
         end;
      end if;
      pragma Assert (Taken = P (N) and Made = Q (N));
      --  Every padding byte consumed by the group contributes one
      --  padding word. Trim proves the subtraction and the exact count.
      Trim (S, I, X, Data, P, Q, N, Real);
      if L < Taken then
         Made := Made - (Taken - L);
         Taken := L;
      end if;
      pragma Assert (Made = Q (Real) and Taken = P (Real));
      Save (T, O, L, Data, Made);
      Preserve (S, Old_T, T, I, O);
      Advance (S, I, T, O, Data, P, Q, Real);
   end Convert;
end FS_Codecs.UTF8_Decode;
