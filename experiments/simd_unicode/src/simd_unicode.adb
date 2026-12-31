with UTF8_Decode;
with UTF16_Model; use UTF16_Model;
with UTF8_Model;  use UTF8_Model;
with UTF8_Blocks; use UTF8_Blocks;
with ASCII_Runs;
with Layouts;     use Layouts;
with Interfaces;  use Interfaces;
with Vectors;     use Vectors;

package body SIMD_Unicode
  with SPARK_Mode
is

   package Prefix is new ASCII_Runs (256);
   package Window is new ASCII_Runs (64);

   use type UTF8_Model.Position;

   --  Further zero padding after the first NUL cannot cause a new
   --  failure. An outstanding continuation there would also have been
   --  required at the first NUL.
   procedure Finish (S : String; Count : UTF8_Model.Offset)
   with
     Ghost,
     Pre  => Count > UTF8_Model.Position (S'Length),
     Post =>
       UTF8_Model.Checked (S, Count)
       = UTF8_Model.Checked (S, UTF8_Model.Position (S'Length) + 1)
   is
      use UTF8_Model;
      N : constant Offset := Position (S'Length);
   begin
      if Checked (S, N + 1) then
         pragma Assert (Valid_At (S, N));
         pragma
           Assert
             (At_Byte (S, N - 1) < 16#C0# and At_Byte (S, N - 2) < 16#E0#);
         pragma
           Assert
             (for all I in Offset range N + 1 .. Count - 1 => Valid_At (S, I));
      end if;
   end Finish;

   --  Prefix.Plain takes a one-based constrained slice. Transfer its
   --  result to the zero-based positions of the original string.
   procedure Prefix_Bytes (S : String; F : Natural)
   with
     Ghost,
     Pre  =>
       S'Length - F >= Prefix.Size
       and then (for all J in Prefix.Narrow'Range =>
                   S (S'First + F + (J - 1)) <= ASCII.DEL),
     Post =>
       (for all J in
          UTF8_Model.Offset
            range UTF8_Model.Position (F)
                  .. UTF8_Model.Position (F)
                     + UTF8_Model.Position (Prefix.Size)
                     - 1 =>
          UTF8_Model.At_Byte (S, J) = 0)
   is
      use UTF8_Model;
   begin
      for J in
        Offset range Position (F) .. Position (F) + Position (Prefix.Size) - 1
      loop
         pragma Assert (Natural (J) - F + 1 in Prefix.Narrow'Range);
         pragma Assert (S (S'First + Natural (J)) <= ASCII.DEL);
         pragma
           Loop_Invariant
             (for all K in Offset range Position (F) .. J =>
                At_Byte (S, K) = 0);
      end loop;
   end Prefix_Bytes;

   function Is_UTF8 (Source : String) return Boolean is
      use UTF8_Model;
      I         : Natural := 0;
      Last, Bad : Bytes := Zero;
      X         : Bytes;
      Plain     : Boolean;
      Tail      : Octets := (others => ASCII.NUL);
   begin
      while Source'Length - I >= Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
         pragma Loop_Variant (Increases => I);
         exit when
           not Prefix.Plain
                 (Source
                    (Source'First
                     + I
                     .. Source'First + I + (Prefix.Size - 1)));
         pragma
           Assert
             (At_Byte (Source, Position (I) - 3) = 0
                and At_Byte (Source, Position (I) - 2) = 0
                and At_Byte (Source, Position (I) - 1) = 0);
         pragma
           Assert
             (for all J in Prefix.Narrow'Range =>
                Source (Source'First + I + (J - 1)) <= ASCII.DEL);
         Prefix_Bytes (Source, I);
         Skip_ASCII
           (Source, Position (I), Position (I) + Position (Prefix.Size));
         I := I + Prefix.Size;
      end loop;
      while Source'Length - I >= 64 loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
         pragma Loop_Variant (Increases => I);
         Inspect (Source, I, Last, Bad, Plain);
         I := I + 64;
      end loop;
      while Source'Length - I >= 16 loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
         pragma Loop_Variant (Increases => I);
         X := Read (Source, I);
         Add (Source, I, Last, X, Bad);
         Last := X;
         I := I + 16;
      end loop;
      if I < Source'Length then
         Tail (1 .. Source'Length - I) :=
           Source (Source'First + I .. Source'Last);
      end if;
      --  Include one extra ASCII byte even at an exact register boundary.
      X := Load (Tail);
      Add (Source, I, Last, X, Bad);
      Finish (Source, Position (I) + 16);
      return All_Zero (Bad);
   end Is_UTF8;

   Two   : constant Encoder := Build (True);
   Three : constant Encoder := Build (False);

   --  Restart the validator at a scalar boundary. Omitted bytes before
   --  the slice cannot require continuations inside it.
   procedure Restart (S : String; I : Natural; Part : String; N : Offset)
   with
     Ghost,
     Pre  =>
       I < S'Length
       and then Boundary (S, Position (I))
       and then Checked (S, Position (I))
       and then Part'Length <= S'Length - I
       and then Part = S (S'First + I .. S'First + I + (Part'Length - 1))
       and then (N = Position (Part'Length)
                 or (Part'Length = S'Length - I
                     and N = Position (Part'Length) + 1)),
     Post => Checked (Part, N) = Checked (S, Position (I) + N)
   is
      F : constant Offset := Position (I);
   begin
      for J in Position range 0 .. N - 1 loop
         pragma Assert (At_Byte (Part, J) = At_Byte (S, F + J));
         pragma
           Assert
             (if J >= 1 then At_Byte (Part, J - 1) = At_Byte (S, F + J - 1));
         pragma
           Assert
             (if J >= 2 then At_Byte (Part, J - 2) = At_Byte (S, F + J - 2));
         pragma
           Assert
             (if J >= 3 then At_Byte (Part, J - 3) = At_Byte (S, F + J - 3));
         pragma Assert (Valid_At (Part, J) = Valid_At (S, F + J));
         pragma
           Loop_Invariant (Checked (Part, J + 1) = Checked (S, F + J + 1));
      end loop;
   end Restart;

   procedure Plain_Bytes (S : String)
   with
     Ghost,
     Pre  =>
       S'Length = 64
       and then (for all J in Offset range 0 .. 63 => At_Byte (S, J) = 0),
     Post =>
       (for all H in Window.Narrow'Range => S (S'First + (H - 1)) <= ASCII.DEL)
   is
   begin
      for H in Window.Narrow'Range loop
         pragma Assert (At_Byte (S, Position (H - 1)) = 0);
         pragma
           Loop_Invariant
             (for all K in 1 .. H => S (S'First + (K - 1)) <= ASCII.DEL);
      end loop;
   end Plain_Bytes;

   procedure Plain_Run
     (S : String; I : Natural; T : Wide_String; O : Natural; N : Positive)
   with
     Ghost,
     Pre  =>
       N <= S'Length - I
       and then N <= T'Length - O
       and then Boundary (S, Position (I))
       and then Checked (S, Position (I))
       and then Decoded (S, T, I, O)
       and then (for all H in 1 .. N => S (S'First + I + (H - 1)) <= ASCII.DEL)
       and then (for all H in 1 .. N =>
                   Wide_Character'Pos (T (T'First + O + (H - 1)))
                   = Character'Pos (S (S'First + I + (H - 1)))),
     Post =>
       Decoded (S, T, I + N, O + N)
       and then Boundary (S, Position (I + N))
       and then Checked (S, Position (I + N))
   is
   begin
      for J in 0 .. N - 1 loop
         pragma Assert (S (S'First + I + J) <= ASCII.DEL);
         pragma
           Assert
             (Wide_Character'Pos (T (T'First + O + J))
                = Character'Pos (S (S'First + I + J)));
         pragma Assert (At_Byte (S, Position (I + J)) = 0);
         pragma Assert (Valid_At (S, Position (I + J)));
         Append (S, T, I + J, O + J, 1);
         pragma
           Loop_Invariant
             (Decoded (S, T, I + J + 1, O + J + 1)
                and Boundary (S, Position (I + J + 1))
                and Checked (S, Position (I + J + 1)));
      end loop;
   end Plain_Run;

   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   is
      I           : Natural := 0;
      O           : Natural;
      Taken, Made : Positive;
      X           : Bytes;
      Tail        : Octets := (others => ASCII.NUL);
      Limit       : Natural := 0;
      Last, Bad   : Bytes;
      Plain       : Boolean;
      End_Pos     : constant Offset := Position (Source'Length) + 1
      with Ghost;
   begin
      Written := 0;
      Success := False;
      while Source'Length - I >= Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma
           Loop_Invariant
             (Decoded (Source, Target, I, I)
                and Boundary (Source, Position (I))
                and Checked (Source, Position (I)));
         pragma Loop_Variant (Increases => I);
         declare
            J      : constant Positive := Source'First + I;
            K      : constant Positive := Target'First + I;
            Before : constant Wide_String := Target
            with Ghost;
         begin
            exit when not Prefix.Plain (Source (J .. J + (Prefix.Size - 1)));
            pragma
              Assert
                (for all H in Prefix.Narrow'Range =>
                   Source (J + (H - 1)) <= ASCII.DEL);
            Prefix.Expand
              (Source (J .. J + (Prefix.Size - 1)),
               Target (K .. K + (Prefix.Size - 1)));
            Preserve (Source, Before, Target, I, I);
            Plain_Run (Source, I, Target, I, Prefix.Size);
            I := I + Prefix.Size;
         end;
      end loop;
      O := I;
      while I < Source'Length loop
         pragma
           Loop_Invariant (I <= Source'Length and O <= I and (I = 0 or O > 0));
         pragma
           Loop_Invariant
             (Decoded (Source, Target, I, O)
                and Boundary (Source, Position (I))
                and Checked (Source, Position (I)));
         pragma Loop_Invariant (Limit <= Source'Length);
         pragma
           Loop_Invariant
             (if I < Limit
                then
                  Checked
                    (Source, Position'Min (End_Pos, Position (Limit) + 15)));
         pragma Loop_Variant (Increases => I);
         declare
            J         : constant Positive := Source'First + I;
            K         : constant Positive := Target'First + O;
            Remaining : constant Positive := Source'Length - I;
         begin
            if I >= Limit then
               if Remaining >= 64 then
                  Last := Zero;
                  Bad := Zero;
                  Inspect (Source (J .. J + 63), 0, Last, Bad, Plain);
                  Restart (Source, I, Source (J .. J + 63), 64);
                  if not All_Zero (Bad) then
                     pragma Assert (not Checked (Source, Position (I) + 64));
                     pragma Assert (not Valid (Source));
                     return;
                  end if;
                  if Plain then
                     declare
                        Before : constant Wide_String := Target
                        with Ghost;
                     begin
                        Window.Expand
                          (Source (J .. J + 63), Target (K .. K + 63));
                        Preserve (Source, Before, Target, I, O);
                        Plain_Bytes (Source (J .. J + 63));
                        pragma
                          Assert
                            (for all H in Window.Narrow'Range =>
                               Source (J + (H - 1)) <= ASCII.DEL);
                        Plain_Run (Source, I, Target, O, 64);
                     end;
                     I := I + 64;
                     O := O + 64;
                  else
                     --  Every group starts with 16 validated bytes.
                     --  Recheck the unused suffix at a scalar boundary.
                     Limit := I + 49;
                  end if;
               else
                  Restart
                    (Source,
                     I,
                     Source (J .. Source'Last),
                     Position (Remaining) + 1);
                  if not Is_UTF8 (Source (J .. Source'Last)) then
                     pragma Assert (not Checked (Source, End_Pos));
                     pragma Assert (not Valid (Source));
                     return;
                  end if;
                  Limit := Source'Length;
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
               UTF8_Decode.Convert (Source, I, Target, O, X, Taken, Made);
               I := I + Taken;
               O := O + Made;
            end if;
         end;
      end loop;
      pragma Assert (Valid_At (Source, Position (I)));
      pragma Assert (Valid (Source));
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
