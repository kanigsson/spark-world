with UTF8_Lookup.AVX2;
with UTF16_Lanes;
with UTF16_Pack;  use UTF16_Pack;
with UTF16_Transfer;
with UTF8_Decode;
with UTF8_Groups;
with UTF16_Model; use UTF16_Model;
with UTF8_Model;  use UTF8_Model;
with UTF8_Blocks; use UTF8_Blocks;
with ASCII_Runs;
with Layouts;     use Layouts;
with Interfaces;  use Interfaces;
with Vectors;     use Vectors;

package body Unicode_Backend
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
      Tail      : Octets := (others => ASCII.NUL);
   begin
      while I <= Source'Length - Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
         pragma Loop_Variant (Increases => I);
         declare
            J    : constant Positive := Source'First + I;
            Part : String renames Source (J .. J + (Prefix.Size - 1));
         begin
            exit when
              not (if Use_AVX2
                   then UTF8_Lookup.AVX2.Plain_Prefix (Part)
                   else Prefix.Plain (Part));
         end;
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
      if Use_AVX2 then
         if Source'Length - I >= 64 then
            UTF8_Lookup.AVX2.Scan (Source, I, Last, Bad);
         end if;
      else
         declare
            Plain : Boolean;
         begin
            while Source'Length - I >= 64 loop
               pragma Loop_Invariant (I <= Source'Length);
               pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
               pragma Loop_Variant (Increases => I);
               Inspect (Source, I, Last, Bad, Plain);
               I := I + 64;
            end loop;
         end;
      end if;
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
      Bits        : Unsigned_64 := 0;
      M           : Unsigned_16;
      Plain, Good : Boolean;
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
      while I < Limit or else Source'Length - I >= 64 loop
         pragma
           Loop_Invariant (I <= Source'Length and O <= I and (I = 0 or O > 0));
         pragma
           Loop_Invariant
             (Decoded (Source, Target, I, O)
                and Boundary (Source, Position (I))
                and Checked (Source, Position (I)));
         pragma Loop_Invariant (Limit <= Source'Length);
         --  A group starting at Limit - 1 can still read 16 bytes.
         pragma
           Loop_Invariant
             (if I < Limit
                then
                  Limit - I <= 49
                  and then Source'Length - Limit >= 15
                  and then UTF8_Groups.Covers
                             (Source, I, Limit - I + 15, Bits));
         pragma
           Loop_Invariant
             (if I < Limit then Checked (Source, Position (Limit) + 15));
         pragma Loop_Variant (Increases => I);
         declare
            J         : constant Positive := Source'First + I;
            K         : constant Positive := Target'First + O;
            Remaining : constant Positive := Source'Length - I;
         begin
            if I >= Limit then
               if Use_AVX2 then
                  UTF8_Lookup.AVX2.Inspect (Source (J .. J + 63), Good, Plain);
               else
                  declare
                     Last, Bad : Bytes := Zero;
                  begin
                     Inspect (Source (J .. J + 63), 0, Last, Bad, Plain);
                     Good := All_Zero (Bad);
                  end;
               end if;
               Restart (Source, I, Source (J .. J + 63), 64);
               if not Good then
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
                  Bits := UTF8_Groups.Window_Mask (Source, I);
               end if;
            end if;
            if I < Limit then
               pragma
                 Assert (UTF8_Groups.Covers (Source, I, Limit - I + 15, Bits));
               X := Load (Source (J .. J + 15));
               M := UTF8_Groups.End_Mask (Bits);
               pragma Assert (UTF8_Groups.Covers (Source, I, 16, Bits));
               pragma Assert (UTF8_Groups.Marked (X, M));
               UTF8_Decode.Convert
                 (Source, I, Target, O, X, Remaining, M, Taken, Made);
               UTF8_Groups.Lemma_Drop (Source, I, Limit - I + 15, Bits, Taken);
               Bits := UTF8_Groups.Drop (Bits, Taken);
               I := I + Taken;
               O := O + Made;
            end if;
         end;
      end loop;

      --  Validate the suffix once, including the sentinel. Use a
      --  register mask per group here to avoid padding a full window.
      if I < Source'Length then
         Restart
           (Source,
            I,
            Source (Source'First + I .. Source'Last),
            Position (Source'Length - I) + 1);
         if not Is_UTF8 (Source (Source'First + I .. Source'Last)) then
            pragma Assert (not Checked (Source, End_Pos));
            pragma Assert (not Valid (Source));
            return;
         end if;
         pragma Assert (Checked (Source, End_Pos));
         while I < Source'Length loop
            pragma
              Loop_Invariant
                (I <= Source'Length and O <= I and (I = 0 or O > 0));
            pragma
              Loop_Invariant
                (Decoded (Source, Target, I, O)
                   and Boundary (Source, Position (I))
                   and Checked (Source, Position (I)));
            pragma Loop_Variant (Increases => I);
            declare
               J         : constant Positive := Source'First + I;
               Remaining : constant Positive := Source'Length - I;
            begin
               if Remaining >= 16 then
                  X := Load (Source (J .. J + 15));
               else
                  Tail (1 .. Remaining) := Source (J .. Source'Last);
                  Tail (Remaining + 1 .. 16) := (others => ASCII.NUL);
                  X := Load (Tail);
               end if;
               M := UTF8_Groups.End_Mask (X);
               UTF8_Decode.Convert
                 (Source, I, Target, O, X, Remaining, M, Taken, Made);
               I := I + Taken;
               O := O + Made;
            end;
         end loop;
      end if;
      pragma Assert (Valid_At (Source, Position (I)));
      pragma Assert (Valid (Source));
      Written := O;
      Success := True;
   end To_UTF16;

   --  The head store writes sixteen bytes. With triples, only its
   --  first 4+Extra1 bytes are live and the tail may overwrite the rest.
   procedure Save
     (T              : in out String;
      O              : Natural;
      Head, Tail     : Octets;
      Kind           : Form;
      Extra1, Extra2 : Extra_Count)
   with
     Inline_Always,
     Pre  => T'Length - O >= 24 and Kind /= Scalar,
     Post =>
       T (T'First .. T'First - 1 + O) = T'Old (T'First .. T'First - 1 + O)
       and then (if Kind = One_Group
                 then
                   T (T'First + O .. T'First + O + 7 + Extra1)
                   = Head (1 .. 8 + Extra1)
                 else
                   T (T'First + O .. T'First + O + 3 + Extra1)
                   = Head (1 .. 4 + Extra1)
                   and T
                         (T'First
                          + O
                          + 4
                          + Extra1
                          .. T'First + O + 7 + Extra1 + Extra2)
                       = Tail (1 .. 4 + Extra2))
   is
      K : constant Positive := T'First + O;
   begin
      T (K .. K + 15) := Head;
      if Kind = Two_Groups then
         declare
            Next : constant Positive := K + (4 + Extra1);
         begin
            T (Next .. Next + 11) := Tail (1 .. 12);
         end;
      end if;
   end Save;

   function Read_Words (S : Wide_String; I : Natural) return Words
   with
     Inline_Always,
     Pre  => S'Length - I >= 8,
     Post =>
       (for all J in Words'Range =>
          UTF16_Transfer.Unit_At (S, I + J)
          = UTF16_Lanes.Code (Read_Words'Result, J))
   is
      Y : constant Bytes := Load (S (S'First + I .. S'First + I + 7));
      X : constant Words := W (Y);
   begin
      for J in Words'Range loop
         pragma
           Assert (Word_At (Y, J) = Wide_Character'Pos (S (S'First + I + J)));
         pragma
           Assert (Natural (X (J)) = Wide_Character'Pos (S (S'First + I + J)));
         pragma
           Assert
             (UTF16_Transfer.Unit_At (S, I + J) = UTF16_Lanes.Code (X, J));
         pragma
           Loop_Invariant
             (for all H in 0 .. J =>
                UTF16_Transfer.Unit_At (S, I + H) = UTF16_Lanes.Code (X, H));
      end loop;
      return X;
   end Read_Words;

   procedure Convert_Eight
     (S    : Wide_String;
      I    : Natural;
      T    : in out String;
      O    : Natural;
      Made : out Natural)
   with
     Inline_Always,
     Pre  =>
       S'Length - I >= 8
       and then T'Length - O >= 24
       and then Decoded (T, S, O, I),
     Post =>
       (if Made = 0
        then Decoded (T, S, O, I)
        else Made in 8 .. 24 and then Decoded (T, S, O + Made, I + 8))
   is
      use UTF16_Transfer;
      X              : constant Words := Read_Words (S, I);
      Head, Tail     : Octets;
      Kind           : Form;
      Extra1, Extra2 : Extra_Count;
      K1, K2         : Pack_Key;
      Before         : constant String := T
      with Ghost;
   begin
      Encode_Group (X, Head, Tail, Kind, Extra1, Extra2, K1, K2);
      if Kind = Scalar then
         Made := 0;
         return;
      end if;
      pragma
        Assert
          (for all J in Words'Range =>
             Unit_At (S, I + J) = UTF16_Lanes.Code (X, J));
      Save (T, O, Head, Tail, Kind, Extra1, Extra2);
      Preserve_Bytes (Before, T, S, O, I);
      if Kind = One_Group then
         Advance
           (S, I, T, O, X, 0, True, Offsets (K1, True), Head, 8 + Extra1);
         Made := 8 + Extra1;
      else
         Advance
           (S, I, T, O, X, 0, False, Offsets (K1, False), Head, 4 + Extra1);
         Advance
           (S,
            I,
            T,
            O + 4 + Extra1,
            X,
            4,
            False,
            Offsets (K2, False),
            Tail,
            4 + Extra2);
         Made := 8 + Extra1 + Extra2;
      end if;
   end Convert_Eight;

   function Continuation (V : Natural) return Character
   is (Character'Val (128 + V mod 64));

   --  Scalar tail and surrogate pairs, including pairs split across
   --  a vector boundary. A lone low surrogate cannot continue a scalar
   --  from the already decoded prefix.
   procedure Convert_One
     (S           : Wide_String;
      I           : Natural;
      T           : in out String;
      O           : Natural;
      Taken, Made : out Natural)
   with
     Inline_Always,
     Pre  =>
       I < S'Length
       and then S'Length <= Natural'Last / 3
       and then T'Length - O >= 3 * (S'Length - I)
       and then Decoded (T, S, O, I),
     Post =>
       (if Taken = 0
        then not UTF16_Model.Valid (S)
        else
          Taken <= S'Length - I
          and then Made in Taken .. 3 * Taken
          and then Decoded (T, S, O + Made, I + Taken))
   is
      use UTF16_Transfer;
      J      : constant Positive := S'First + I;
      K      : constant Positive := T'First + O;
      V      : Natural := Wide_Character'Pos (S (J));
      L      : Natural;
      Before : constant String := T
      with Ghost;
   begin
      Taken := 0;
      Made := 0;
      if V < 128 then
         T (K) := Character'Val (V);
         Made := 1;
      elsif V < 2048 then
         T (K) := Character'Val (192 + V / 64);
         T (K + 1) := Continuation (V);
         Made := 2;
      elsif V not in 16#D800# .. 16#DFFF# then
         T (K) := Character'Val (224 + V / 4096);
         T (K + 1) := Continuation (V / 64);
         T (K + 2) := Continuation (V);
         Made := 3;
      else
         if V >= 16#DC00# or else J = S'Last then
            Well_Formed (T, S, O, I);
            pragma Assert (not UTF16_Model.Valid (S));
            return;
         end if;
         L := Wide_Character'Pos (S (J + 1));
         if L not in 16#DC00# .. 16#DFFF# then
            pragma Assert (not UTF16_Model.Valid (S));
            return;
         end if;
         V := 65536 + (V - 16#D800#) * 1024 + (L - 16#DC00#);
         T (K .. K + 3) :=
           (Character'Val (240 + V / 262144),
            Continuation (V / 4096),
            Continuation (V / 64),
            Continuation (V));
         Preserve_Bytes (Before, T, S, O, I);
         Pair (S, I, T, O, V);
         Taken := 2;
         Made := 4;
         return;
      end if;
      Preserve_Bytes (Before, T, S, O, I);
      Single (S, I, T, O, O + Made);
      Taken := 1;
   end Convert_One;

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean)
   is
      I           : Natural := 0;
      O           : Natural;
      Taken, Made : Natural;
   begin
      Written := 0;
      Success := False;
      while Source'Length - I >= Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (Decoded (Target, Source, I, I));
         pragma Loop_Variant (Increases => I);
         declare
            J      : constant Positive := Source'First + I;
            K      : constant Positive := Target'First + I;
            Before : constant String := Target
            with Ghost;
         begin
            exit when not Prefix.Plain (Source (J .. J + (Prefix.Size - 1)));
            pragma
              Assert
                (for all H in Prefix.Wide'Range =>
                   Wide_Character'Pos (Source (J + (H - 1))) < 128);
            Prefix.Compress
              (Source (J .. J + (Prefix.Size - 1)),
               Target (K .. K + (Prefix.Size - 1)));
            Preserve_Bytes (Before, Target, Source, I, I);
            UTF16_Transfer.Plain_Run (Source, Target, I, Prefix.Size);
            I := I + Prefix.Size;
         end;
      end loop;
      O := I;
      while I < Source'Length loop
         pragma Loop_Invariant (I <= Source'Length and then O in I .. 3 * I);
         pragma Loop_Invariant (Decoded (Target, Source, O, I));
         pragma Loop_Variant (Increases => I);
         if Source'Length - I >= 8 then
            Convert_Eight (Source, I, Target, O, Made);
         else
            Made := 0;
         end if;
         if Made = 0 then
            Convert_One (Source, I, Target, O, Taken, Made);
            if Taken = 0 then
               return;
            end if;
         else
            Taken := 8;
         end if;
         I := I + Taken;
         O := O + Made;
      end loop;
      Complete (Target, Source, O, I);
      Written := O;
      Success := True;
   end To_UTF8;
end Unicode_Backend;
