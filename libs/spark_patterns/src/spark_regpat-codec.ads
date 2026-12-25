with Pattern_Bytes;
with Regpat_Syntax; use Regpat_Syntax;

private package Spark_Regpat.Codec
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  PC is the offset just before the instruction. Decoding is total,
   --  including for a truncated buffer in an unsuccessful compilation.
   function Read (Code : Tape; I : Positive) return Octet
   is (if I in Integer (Code'First) .. Integer (Code'Last)
       then Code (Program_Size (I))
       else 0)
   with Inline;

   subtype Assertion_Tag is
     Octet range Opcode'Pos (Begin_Line) .. Opcode'Pos (End_Data);
   function Decode (Code : Tape; PC : Address) return Instruction
   with Inline, Post => Decode'Result.Repeat.Low <= Decode'Result.Repeat.High;
   pragma
     Postcondition
       (Static =>
          (if Read (Code, PC + 1) >= 32
           then
             Decode'Result
             = (Literal, Character'Val (Read (Code, PC + 1)), Once)));

   pragma
     Postcondition
       (Static =>
          (if Read (Code, PC + 1) in Assertion_Tag
           then
             Decode'Result
             = (Opcode'Val (Read (Code, PC + 1)), ASCII.NUL, Once)));

   --  Delimiter lookup only needs the opcode and the encoded length.
   type Layout is record
      Op   : Opcode;
      Size : Positive range 1 .. 39;
   end record;
   function Inspect (Code : Tape; PC : Address) return Layout
   with
     Inline,
     Post =>
       (Static =>
          Inspect'Result.Op = Decode (Code, PC).Op
          and then Inspect'Result.Size = Cost (Decode (Code, PC)));

   --  Share the masks across all compiled patterns. The second lookup
   --  can run in parallel with the byte fetch from the class bitmap.
   type Masks is array (Natural range 0 .. 7) of Octet;
   Bits : constant Masks := [1, 2, 4, 8, 16, 32, 64, 128];

   function Test_Bit (Value : Octet; C : Character) return Boolean
   is ((Value and Bits (Character'Pos (C) mod 8)) /= 0)
   with Inline;

   function Bitmap
     (Code : Tape; First : Positive; C : Character) return Boolean
   is (Test_Bit (Code (Program_Size (First + Character'Pos (C) / 8)), C))
   with Pre => Code'First = 1 and First <= Integer (Code'Last) - 31, Inline;

   function Member
     (Code : Tape; PC : Address; Head : Instruction; C : Character)
      return Boolean
   with Inline;
   pragma
     Postcondition
       (Static =>
          (declare
             I : constant Positive := PC + Header_Size (Head) + 1;
           begin
             (if Code'First = 1 and then I <= Integer (Code'Last) - 31
              then Member'Result = Bitmap (Code, I, C))));

   --  A read outside either buffer supplies zero. Padding does not
   --  contribute instructions or change a character-class predicate.
   function Same_Bytes (L, R : Tape) return Boolean
   is (for all I in Positive => Read (L, I) = Read (R, I))
   with Ghost => Static;

   procedure No_References (Code : Tape)
   with
     Ghost => Static,
     Pre   => (for all X of Code => X /= Opcode'Pos (Reference)),
     Post  => (for all PC in Address => Decode (Code, PC).Op /= Reference);

   procedure Lemma_Decode (L, R : Tape; PC : Address)
   with
     Ghost => Static,
     Pre   => Same_Bytes (L, R),
     Post  => Decode (L, PC) = Decode (R, PC);

   procedure Lemma_Member
     (L, R : Tape; PC : Address; H : Instruction; C : Character)
   with
     Ghost => Static,
     Pre   => Same_Bytes (L, R),
     Post  => Member (L, PC, H, C) = Member (R, PC, H, C);

   function Encoded (Code : Tape; PC : Address; T : Token) return Boolean
   with Ghost => Static;
   function Valid (T : Token) return Boolean
   is (T.Head.Repeat.Low <= T.Head.Repeat.High
       and then (T.Head.Op in Literal | Open | Reference
                 or T.Head.Arg = ASCII.NUL))
   with Ghost => Static;

   procedure Witness_Literal (Code : Tape; PC : Address; T : Token)
   with
     Ghost => Static,
     Pre   =>
       Code'First = 1
       and then PC < Integer (Code'Last)
       and then Plain (T.Head)
       and then Read (Code, PC + 1) = Character'Pos (T.Head.Arg),
     Post  => Encoded (Code, PC, T);

   procedure Put (Code : in out Tape; PC : Address; T : Token)
   with
     Pre  => Code'First = 1 and PC + Cost (T.Head) <= Integer (Code'Last),
     Post =>
       (Static =>
          Encoded (Code, PC, T)
          and then (for all J in 1 .. Program_Size (PC) =>
                      Code (J) = Code'Old (J))
          and then (for all J in
                      PC + Cost (T.Head) + 1 .. Natural (Code'Last) =>
                      Read (Code, J) = Read (Code'Old, J)));

   --  One byte of the specified representation of a source token.
   function Field (T : Token; J : Positive) return Octet
   with Pre => J <= Cost (T.Head);

   procedure Lemma_Field (Code : Tape; PC : Address; T : Token; J : Positive)
   with
     Ghost => Static,
     Pre   => Encoded (Code, PC, T) and then J <= Cost (T.Head),
     Post  => Read (Code, PC + J) = Field (T, J);

   procedure Preserve (Before, After : Tape; PC, Limit : Address; T : Token)
   with
     Ghost => Static,
     Pre   =>
       Before'First = 1
       and then After'First = 1
       and then Integer (Before'Last) >= Limit
       and then Integer (After'Last) >= Limit
       and then PC + Cost (T.Head) <= Limit
       and then Encoded (Before, PC, T)
       and then (for all J in 1 .. Program_Size (Limit) =>
                   After (J) = Before (J)),
     Post  => Encoded (After, PC, T);

   --  Each emitted instruction, including all 256 possible members
   --  of a character class, has the same semantics after decoding.
   procedure Round_Trip (Code : Tape; PC : Address; T : Token)
   with
     Ghost => Static,
     Pre   => Valid (T) and then Encoded (Code, PC, T),
     Post  =>
       Decode (Code, PC) = T.Head
       and then (if T.Head.Op = Class
                 then
                   (for all C in Character =>
                      Member (Code, PC, T.Head, C)
                      = Pattern_Bytes.Contains (T.Bytes, C)));
end Spark_Regpat.Codec;
