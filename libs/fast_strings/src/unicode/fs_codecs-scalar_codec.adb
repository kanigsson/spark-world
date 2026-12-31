with FS_Codecs.UTF16_Scalar;

package body FS_Codecs.Scalar_Codec
  with SPARK_Mode
is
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
   is
      use UTF16_Scalar;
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

   --  Decode one complete scalar at a time. The input need not be
   --  validated in advance, including when it ends inside a scalar.
   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   is
      use UTF8_Model;
      I, O : Natural := 0;
   begin
      Written := 0;
      Success := False;
      while I < Source'Length loop
         pragma
           Loop_Invariant (I <= Source'Length and O <= I and (I = 0 or O > 0));
         pragma Loop_Invariant (Decoded (Source, Target, I, O));
         pragma
           Loop_Invariant
             (Checked (Source, Position (I))
                and Boundary (Source, Position (I)));
         pragma Loop_Variant (Increases => I);
         declare
            W      : constant Natural := Next (Source, Position (I));
            J      : constant Positive := Target'First + O;
            V      : Natural;
            Before : constant Wide_String := Target
            with Ghost;
         begin
            if W = 0 then
               Reject (Source, Position (I));
               return;
            end if;
            Consume (Source, Position (I), W);
            V := Value (Source, Position (I), W);
            if W = 4 then
               Target (J) :=
                 Wide_Character'Val (16#D800# + (V - 65536) / 1024);
               Target (J + 1) :=
                 Wide_Character'Val (16#DC00# + (V - 65536) mod 1024);
            else
               Target (J) := Wide_Character'Val (V);
            end if;
            Preserve (Source, Before, Target, I, O);
            Append (Source, Target, I, O, W);
            I := I + W;
            O := O + Length (W);
         end;
      end loop;
      pragma Assert (Valid_At (Source, Position (I)));
      Written := O;
      Success := True;
   end To_UTF16;

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean)
   is
      I           : Natural := 0;
      O           : Natural := 0;
      Taken, Made : Natural;
   begin
      Written := 0;
      Success := False;
      while I < Source'Length loop
         pragma Loop_Invariant (I <= Source'Length and then O in I .. 3 * I);
         pragma Loop_Invariant (Decoded (Target, Source, O, I));
         pragma Loop_Variant (Increases => I);
         Convert_One (Source, I, Target, O, Taken, Made);
         if Taken = 0 then
            return;
         end if;
         I := I + Taken;
         O := O + Made;
      end loop;
      Complete (Target, Source, O, I);
      Written := O;
      Success := True;
   end To_UTF8;
end FS_Codecs.Scalar_Codec;
