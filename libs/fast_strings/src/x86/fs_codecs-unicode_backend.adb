with FS_Codecs.Scalar_Codec;
with FS_Codecs.UTF16_Scalar; use FS_Codecs.UTF16_Scalar;
with FS_Codecs.Validation_AVX2;
with FS_Codecs.Validation_SSE;
with FS_Codecs.UTF8_Lookup.AVX2;
with FS_Codecs.UTF16_Lanes;
with FS_Codecs.UTF16_Pack;   use FS_Codecs.UTF16_Pack;
with FS_Codecs.UTF16_Transfer;
with FS_Codecs.UTF8_Decode;
with FS_Codecs.UTF8_Groups;
with FS_Codecs.UTF16_Model;  use FS_Codecs.UTF16_Model;
with FS_Codecs.UTF8_Model;   use FS_Codecs.UTF8_Model;
with FS_Codecs.UTF8_Blocks;  use FS_Codecs.UTF8_Blocks;
with FS_Codecs.ASCII_Runs;
with FS_Codecs.Layouts;      use FS_Codecs.Layouts;
with Interfaces;             use Interfaces;
with FS_Codecs.Vectors;      use FS_Codecs.Vectors;

package body FS_Codecs.Unicode_Backend
  with SPARK_Mode
is

   package Prefix is new ASCII_Runs (256);
   package Window is new ASCII_Runs (64);

   use type UTF8_Model.Position;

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
         if not (if Use_AVX2
                 then
                   Validation_AVX2.Is_UTF8
                     (Source (Source'First + I .. Source'Last))
                 else
                   Validation_SSE.Is_UTF8
                     (Source (Source'First + I .. Source'Last)))
         then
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
          Unit_At (S, I + J) = UTF16_Lanes.Code (Read_Words'Result, J))
   is
      Y : constant Bytes := Load (S (S'First + I .. S'First + I + 7));
      X : constant Words := W (Y);
   begin
      for J in Words'Range loop
         pragma
           Assert (Word_At (Y, J) = Wide_Character'Pos (S (S'First + I + J)));
         pragma
           Assert (Natural (X (J)) = Wide_Character'Pos (S (S'First + I + J)));
         pragma Assert (Unit_At (S, I + J) = UTF16_Lanes.Code (X, J));
         pragma
           Loop_Invariant
             (for all H in 0 .. J =>
                Unit_At (S, I + H) = UTF16_Lanes.Code (X, H));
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
            Scalar_Codec.Convert_One (Source, I, Target, O, Taken, Made);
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
end FS_Codecs.Unicode_Backend;
