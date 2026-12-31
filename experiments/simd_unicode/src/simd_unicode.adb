with ASCII_Runs;
with Layouts;    use Layouts;
with Interfaces; use Interfaces;
with Vectors;    use Vectors;

package body SIMD_Unicode
  with SPARK_Mode
is

   --  Keiser-Lemire lookup validation. A set bit in the intersection of
   --  three tables identifies an illegal pair, except bit 7 which identifies
   --  adjacent continuations. Those are required exactly when a lead two
   --  or three positions back needs another continuation.
   --
   --  Byte constants encode the lookup4 flags from simdutf
   --  (see LICENSE-simdutf). From least to most significant they mark
   --  a missing continuation, an excess continuation, overlong E0,
   --  out-of-range F4..FF, surrogate ED, overlong C0/C1, illegal
   --  F0/F5..FF followed by 80..8F, and adjacent continuations.
   function Errors (Prev, X : Bytes) return Bytes
   with Inline_Always, Global => null
   is
      High_Lead : constant Bytes :=
        (0 .. 7  => 2,
         8 .. 11 => 16#80#,
         12      => 33,
         13      => 1,
         14      => 21,
         15      => 73);
      Low_Lead  : constant Bytes :=
        (0      => 16#E7#,
         1      => 16#A3#,
         2 .. 3 => 16#83#,
         4      => 16#8B#,
         13     => 16#DB#,
         others => 16#CB#);
      High_Next : constant Bytes :=
        (8 => 16#E6#, 9 => 16#AE#, 10 .. 11 => 16#BA#, others => 1);
      Nibble    : constant Bytes := (others => 15);
      P1        : constant Bytes := Previous (X, Prev, 1);
      P2        : constant Bytes := Previous (X, Prev, 2);
      P3        : constant Bytes := Previous (X, Prev, 3);
      Flags     : constant Bytes :=
        Shuffle (High_Lead, B (Right (W (P1), 4)) and Nibble)
        and Shuffle (Low_Lead, P1 and Nibble)
        and Shuffle (High_Next, B (Right (W (X), 4)) and Nibble);
      Required  : constant Bytes :=
        (P2 and Greater (P2, (others => 16#DF#)))
        or (P3 and Greater (P3, (others => 16#EF#)));
   begin
      return Flags xor (Required and Bytes'(others => 16#80#));
   end Errors;

   package Prefix is new ASCII_Runs (256);
   package Window is new ASCII_Runs (64);
   subtype Block is Window.Narrow;

   procedure Inspect (S : Block; Last, Bad : in out Bytes; Plain : out Boolean)
   with Inline_Always, Global => null
   is
      A  : constant Bytes := Load (S (1 .. 16));
      B1 : constant Bytes := Load (S (17 .. 32));
      C  : constant Bytes := Load (S (33 .. 48));
      D  : constant Bytes := Load (S (49 .. 64));
   begin
      Plain := Mask (A or B1 or C or D) = 0;
      if not Plain then
         Bad :=
           Bad
           or Errors (Last, A)
           or Errors (A, B1)
           or Errors (B1, C)
           or Errors (C, D);
         Last := D;
      elsif Mask (Last) /= 0 then
         Bad := Bad or Errors (Last, Zero);
         Last := Zero;
      end if;
   end Inspect;

   function Widen (X : Bytes) return Units
   is (Store
         (Shuffle
            (X,
             (0      => 0,
              2      => 1,
              4      => 2,
              6      => 3,
              8      => 4,
              10     => 5,
              12     => 6,
              14     => 7,
              others => 16#FF#))))
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Wide_Character'Pos (Widen'Result (I + 1)) = Integer (X (I)));

   function Is_UTF8 (Source : String) return Boolean is
      I         : Natural := 0;
      Last, Bad : Bytes := Zero;
      X         : Bytes;
      Plain     : Boolean;
      Tail      : Octets := (others => ASCII.NUL);
   begin
      while Source'Length - I >= Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Variant (Increases => I);
         exit when
           not Prefix.Plain
                 (Source
                    (Source'First
                     + I
                     .. Source'First + I + (Prefix.Size - 1)));
         I := I + Prefix.Size;
      end loop;
      while Source'Length - I >= 64 loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Variant (Increases => I);
         declare
            J : constant Positive := Source'First + I;
         begin
            Inspect (Source (J .. J + 63), Last, Bad, Plain);
            I := I + 64;
         end;
      end loop;
      while Source'Length - I >= 16 loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Variant (Increases => I);
         X := Load (Source (Source'First + I .. Source'First + I + 15));
         Bad := Bad or Errors (Last, X);
         Last := X;
         I := I + 16;
      end loop;
      if I < Source'Length then
         Tail (1 .. Source'Length - I) :=
           Source (Source'First + I .. Source'Last);
      end if;
      --  An extra ASCII byte detects truncation even at an exact boundary.
      return All_Zero (Bad or Errors (Last, Load (Tail)));
   end Is_UTF8;

   Decode : constant Decoder := Build;
   Two    : constant Encoder := Build (True);
   Three  : constant Encoder := Build (False);

   --  Gather reverses each character, padding with zeros. The low byte
   --  holds ASCII or a final continuation. Bit 6 is zero on continuations.
   function Combine (X : Bytes) return Bytes with Inline_Always, Global => null
   is
      Low  : constant Bytes := B (Words'(others => 127));
      High : constant Bytes := B (Words'(others => 16#3F00#));
   begin
      return (X and Low) or B (Right (W (X and High), 2));
   end Combine;

   procedure Decode_Group
     (X : Bytes; Result : out Units; Taken, Made : out Positive)
   with
     Global => null,
     Inline_Always,
     Post   => Taken in 3 .. 16 and Made in 1 .. 8
   is
      --  In signed order, 80..BF precede C0. Shift to mark ends.
      Ends           : constant Natural :=
        Natural
          (Shift_Right
             (not Unsigned_16 (Mask (Greater ((others => 16#C0#), X))), 1));
      Three_Leads    : constant Bytes :=
        (0 => 0, 2 => 3, 4 => 6, 6 => 9, 8 => 12, others => 16#FF#);
      Gathered_Leads : constant Bytes :=
        (0 => 2, 2 => 6, 4 => 10, 6 => 14, others => 16#FF#);
      S              : Step;
      Y, Z           : Bytes;
   begin
      if Ends mod 256 = 255 then
         Result := Widen (X);
         Taken := 8;
         Made := 8;
      elsif Ends = 16#2AAA# and then X (14) in 16#80# .. 16#DF# then
         --  Bit 15 is outside this window. Check the last lead too.
         --  Seven pairs followed by a triple have the same end mask.
         Result :=
           Store
             (Combine
                (Shuffle
                   (X,
                    (1, 0, 3, 2, 5, 4, 7, 6, 9, 8, 11, 10, 13, 12, 15, 14))));
         Taken := 16;
         Made := 8;
      elsif Ends = 16#4924# then
         Result :=
           Store
             (Combine
                (Shuffle
                   (X, (2, 1, 5, 4, 8, 7, 11, 10, 14, 13, others => 16#FF#)))
              or B (Left (W (Shuffle (X, Three_Leads)), 12)));
         Taken := 15;
         Made := 5;
      else
         S := Decode.Lookup (Ends mod 4096);
         Taken := S.Count;
         Y := Shuffle (X, Decode.Gather (S.Id));
         Z := Combine (Y);
         if S.Id < 64 then
            Result := Store (Z);
            Made := 6;
         elsif S.Id < 145 then
            --  Each lane holds twelve low bits and a third byte.
            Result :=
              Store
                (Shuffle (Z, (0, 1, 4, 5, 8, 9, 12, 13, others => 16#FF#))
                 or B (Left (W (Shuffle (Y, Gathered_Leads)), 12)));
            Made := 4;
         else
            --  Three characters, each potentially supplementary.
            declare
               P : constant Units := Store (Z);
               N : Natural := 0;
            begin
               Result := (others => Wide_Character'First);
               for J in 0 .. 2 loop
                  pragma Loop_Invariant (N in J .. 2 * J);
                  declare
                     Lo : constant Natural :=
                       Wide_Character'Pos (P (2 * J + 1)) mod 4096;
                     Hi : constant Natural :=
                       Wide_Character'Pos (P (2 * J + 2));
                  begin
                     if Y (4 * J + 3) = 0 then
                        Result (N + 1) :=
                          Wide_Character'Val ((Hi mod 16) * 4096 + Lo);
                        N := N + 1;
                     else
                        --  Remove the two header bits still present in
                        --  the high half, then subtract the UTF-16 bias.
                        Result (N + 1) :=
                          Wide_Character'Val
                            (16#D7C0# + (Hi mod 512) * 4 + Lo / 1024);
                        Result (N + 2) :=
                          Wide_Character'Val (16#DC00# + Lo mod 1024);
                        N := N + 2;
                     end if;
                  end;
               end loop;
               Made := N;
            end;
         end if;
      end if;
   end Decode_Group;

   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   is
      I           : Natural := 0;
      O           : Natural;
      Taken, Made : Positive;
      Data        : Units;
      X           : Bytes;
      Tail        : Octets := (others => ASCII.NUL);
      Limit       : Natural := 0;
      Last, Bad   : Bytes;
      Plain       : Boolean;
   begin
      Written := 0;
      Success := False;
      while Source'Length - I >= Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Variant (Increases => I);
         declare
            J : constant Positive := Source'First + I;
            K : constant Positive := Target'First + I;
         begin
            exit when not Prefix.Plain (Source (J .. J + (Prefix.Size - 1)));
            Prefix.Expand
              (Source (J .. J + (Prefix.Size - 1)),
               Target (K .. K + (Prefix.Size - 1)));
            I := I + Prefix.Size;
         end;
      end loop;
      O := I;
      while I < Source'Length loop
         pragma
           Loop_Invariant (I <= Source'Length and O <= I and (I = 0 or O > 0));
         pragma Loop_Invariant (Limit <= Source'Length);
         pragma Loop_Variant (Increases => I);
         declare
            J         : constant Positive := Source'First + I;
            K         : constant Positive := Target'First + O;
            Remaining : constant Positive := Source'Length - I;
         begin
            --  Start validation at a character boundary. Only start a
            --  group with 16 checked bytes available, then recheck the
            --  unused suffix with the next block. The final short block
            --  gets an explicit end-of-input check.
            if I >= Limit then
               if Remaining >= 64 then
                  Last := Zero;
                  Bad := Zero;
                  Inspect (Source (J .. J + 63), Last, Bad, Plain);
                  if not All_Zero (Bad) then
                     return;
                  end if;
                  if Plain then
                     Window.Expand
                       (Source (J .. J + 63), Target (K .. K + 63));
                     I := I + 64;
                     O := O + 64;
                  else
                     Limit := I + 49;
                  end if;
               elsif Is_UTF8 (Source (J .. Source'Last)) then
                  Limit := Source'Length;
               else
                  return;
               end if;
            end if;
            if I < Limit then
               if Remaining >= 16 then
                  X := Load (Source (J .. J + 15));
               else
                  Tail (1 .. Remaining) := Source (J .. Source'Last);
                  Tail (Remaining + 1 .. 16) := (others => ASCII.NUL);
                  X := Load (Tail);
               end if;
               Decode_Group (X, Data, Taken, Made);
               --  Each consumed padding byte contributes one NUL word.
               --  Check the table's progress independently of SIMD semantics.
               if Made > Taken or else Taken - Made >= Remaining then
                  return;
               end if;
               if Remaining < Taken then
                  Made := Made - (Taken - Remaining);
                  Taken := Remaining;
               end if;
               if Remaining >= 8 then
                  Target (K .. K + 7) := Data;
               else
                  Target (K .. K + (Made - 1)) := Data (1 .. Made);
               end if;
               I := I + Taken;
               O := O + Made;
            end if;
         end;
      end loop;
      Written := O;
      Success := True;
   end To_UTF16;

   --  Emit eight words in reverse byte order per lane, then compact
   --  using either one shuffle for pairs or two for triples.
   type Form is (Scalar, One_Group, Two_Groups);
   subtype Extra_Count is Natural range 0 .. 8;
   procedure Encode_Group
     (X              : Bytes;
      Head, Tail     : out Octets;
      Kind           : out Form;
      Extra1, Extra2 : out Extra_Count)
   with Global => null, Inline_Always
   is
      Biased                     : constant Words :=
        W (X xor B (Words'(others => 16#8000#)));
      Multi                      : constant Bytes :=
        B (Above (Biased, (others => 16#807F#)));
      Triple                     : constant Bytes :=
        B (Above (Biased, (others => 16#87FF#)));
      Last, Middle, Pairs, First : Bytes;
      Bits                       : Natural;
      K1, K2                     : Pack_Key;

   begin
      Tail := (others => ASCII.NUL);
      Extra2 := 0;
      if All_Zero (Multi) then
         Head := Store (Pack (W (X), W (X)));
         Kind := One_Group;
         Extra1 := 0;
         return;
      end if;
      --  D800..DFFF share the top five bits.
      if not All_Zero
               (B
                  (Equal
                     (W (X and B (Words'(others => 16#F800#))),
                      (others => 16#D800#))))
      then
         Head := Tail;
         Kind := Scalar;
         Extra1 := 0;
         return;
      end if;
      --  Change the low byte from 0xxxxxxx to 10xxxxxx on multibyte
      --  lanes. The second byte is either 110xxxxx or 10xxxxxx.
      Last :=
        (X and B (Words'(others => 127)))
        or (Multi and B (Words'(others => 128)));
      Last :=
        Last
        and (B (Words'(others => 16#FFFF#))
             xor (Multi and B (Words'(others => 64))));
      Middle :=
        (B (Right (W (X), 6)) and B (Words'(others => 63)))
        or (B (Words'(others => 192))
            xor (Triple and B (Words'(others => 64))));
      Pairs := Last or B (Left (W (Middle), 8));
      if All_Zero (Triple) then
         K1 := Mask (Pack (W (Multi), W (Multi))) mod 256;
         Head := Store (Shuffle (Pairs, Two.Scatter (K1)));
         Kind := One_Group;
         Extra1 := Two.Extra (K1);
      else
         First := B (Right (W (X), 12)) or B (Words'(others => 224));
         Bits :=
           Mask
             ((Multi and B (Words'(others => 255)))
              or (Triple and B (Words'(others => 16#FF00#))));
         K1 := Bits mod 256;
         K2 := Bits / 256;
         Kind := Two_Groups;
         Extra1 := Three.Extra (K1);
         Extra2 := Three.Extra (K2);
         Head :=
           Store
             (Shuffle
                (B (Zip_Low (W (Pairs), W (First))), Three.Scatter (K1)));
         Tail :=
           Store
             (Shuffle
                (B (Zip_High (W (Pairs), W (First))), Three.Scatter (K2)));
      end if;
   end Encode_Group;

   function Continuation (V : Natural) return Character
   is (Character'Val (128 + V mod 64));

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean)
   is
      I              : Natural := 0;
      O              : Natural;
      Extra1, Extra2 : Extra_Count;
      Kind           : Form;
      Head, Tail     : Octets;
   begin
      Written := 0;
      Success := False;
      while Source'Length - I >= Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Variant (Increases => I);
         declare
            J : constant Positive := Source'First + I;
            K : constant Positive := Target'First + I;
         begin
            exit when not Prefix.Plain (Source (J .. J + (Prefix.Size - 1)));
            Prefix.Compress
              (Source (J .. J + (Prefix.Size - 1)),
               Target (K .. K + (Prefix.Size - 1)));
            I := I + Prefix.Size;
         end;
      end loop;
      O := I;
      while I < Source'Length loop
         pragma Loop_Invariant (I <= Source'Length and then O in I .. 3 * I);
         pragma Loop_Variant (Increases => I);
         declare
            J    : constant Positive := Source'First + I;
            K    : constant Positive := Target'First + O;
            V, T : Natural;
         begin
            if Source'Length - I >= 8 then
               Encode_Group
                 (Load (Source (J .. J + 7)),
                  Head,
                  Tail,
                  Kind,
                  Extra1,
                  Extra2);
            else
               Head := (others => ASCII.NUL);
               Tail := Head;
               Kind := Scalar;
               Extra1 := 0;
               Extra2 := 0;
            end if;
            if Kind /= Scalar then
               Target (K .. K + 15) := Head;
               if Kind = Two_Groups then
                  Target (K + 4 + Extra1 .. K + 15 + Extra1) := Tail (1 .. 12);
                  O := O + 8 + Extra1 + Extra2;
               else
                  O := O + 8 + Extra1;
               end if;
               I := I + 8;
            else
               --  Scalar tail and surrogate pairs, including pairs split
               --  across a vector boundary.
               V := Wide_Character'Pos (Source (J));
               if V < 128 then
                  Target (K) := Character'Val (V);
                  O := O + 1;
               elsif V < 2048 then
                  Target (K) := Character'Val (192 + V / 64);
                  Target (K + 1) := Continuation (V);
                  O := O + 2;
               elsif V not in 16#D800# .. 16#DFFF# then
                  Target (K) := Character'Val (224 + V / 4096);
                  Target (K + 1) := Continuation (V / 64);
                  Target (K + 2) := Continuation (V);
                  O := O + 3;
               else
                  if V >= 16#DC00# or else J = Source'Last then
                     return;
                  end if;
                  T := Wide_Character'Pos (Source (J + 1));
                  if T not in 16#DC00# .. 16#DFFF# then
                     return;
                  end if;
                  V := 65536 + (V - 16#D800#) * 1024 + (T - 16#DC00#);
                  Target (K) := Character'Val (240 + V / 262144);
                  Target (K + 1) := Continuation (V / 4096);
                  Target (K + 2) := Continuation (V / 64);
                  Target (K + 3) := Continuation (V);
                  I := I + 1;
                  O := O + 4;
               end if;
               I := I + 1;
            end if;
         end;
      end loop;
      Written := O;
      Success := True;
   end To_UTF8;
end SIMD_Unicode;
