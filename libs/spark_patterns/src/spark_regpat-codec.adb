with Pattern_Bytes; use Pattern_Bytes;

package body Spark_Regpat.Codec
  with SPARK_Mode
is
   Greedy    : constant Octet := 30;
   Reluctant : constant Octet := 31;

   --  A short tag encodes star, plus or optional, followed by
   --  the three corresponding lazy variants.
   subtype Short_Tag is Octet range 24 .. 29;
   function Encode_Short (Q : Multiplier) return Short_Tag
   is ((if Q.Lazy then 27 else 24)
       + (if Q.High = 1 then 2 elsif Q.Low = 0 then 0 else 1))
   with Inline;

   function Decode_Short (Tag : Short_Tag) return Multiplier
   is ((Low  => (if Tag in 25 | 28 then 1 else 0),
        High => (if Tag in 26 | 29 then 1 else Unlimited),
        Lazy => Tag >= 27))
   with Inline;

   function Member
     (Code : Tape; PC : Address; Head : Instruction; C : Character)
      return Boolean
   is (Test_Bit
         (Read (Code, PC + Header_Size (Head) + 1 + Character'Pos (C) / 8),
          C));

   function Field (T : Token; J : Positive) return Octet
   is (declare
         H : constant Instruction := T.Head;
         K : constant Positive := Header_Size (H);
       begin
         (if J > K
          then Octet (T.Bytes (J - K - 1))
          elsif Plain (H)
            or else (J = K and H.Op in Literal | Open | Reference)
          then Character'Pos (H.Arg)
          elsif J = 1 + Prefix_Size (H.Repeat)
          then Opcode'Pos (H.Op)
          elsif J = 1 and then Short (H.Repeat)
          then Encode_Short (H.Repeat)
          else
            (case J is
               when 1      => (if H.Repeat.Lazy then Reluctant else Greedy),
               when 2      => Octet (H.Repeat.Low / 256),
               when 3      => Octet (H.Repeat.Low mod 256),
               when 4      => Octet (H.Repeat.High / 256),
               when others => Octet (H.Repeat.High mod 256))));

   function Encoded (Code : Tape; PC : Address; T : Token) return Boolean
   is (Code'First = 1
       and then PC + Cost (T.Head) <= Integer (Code'Last)
       and then (for all J in 1 .. Cost (T.Head) =>
                   Read (Code, PC + J) = Field (T, J)));

   procedure Witness_Literal (Code : Tape; PC : Address; T : Token) is
   begin
      pragma
        Assert (Cost (T.Head) = 1 and then Read (Code, PC + 1) = Field (T, 1));
   end Witness_Literal;

   procedure Put (Code : in out Tape; PC : Address; T : Token) is
      K : constant Positive := Header_Size (T.Head);
   begin
      for J in 1 .. K loop
         Code (Program_Size (PC + J)) := Field (T, J);
         pragma
           Loop_Invariant
             (Static =>
                (for all I in 1 .. J => Read (Code, PC + I) = Field (T, I)));
         pragma
           Loop_Invariant
             (Static =>
                (for all I in 1 .. Program_Size (PC) =>
                   Code (I) = Code'Loop_Entry (I)));
         pragma
           Loop_Invariant
             (Static =>
                (for all I in PC + Cost (T.Head) + 1 .. Natural (Code'Last) =>
                   Read (Code, I) = Read (Code'Loop_Entry, I)));
      end loop;
      if T.Head.Op = Class then
         for J in Block loop
            Code (Program_Size (PC + K + J + 1)) := Octet (T.Bytes (J));
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in 1 .. K + J + 1 =>
                      Read (Code, PC + I) = Field (T, I)));
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in 1 .. Program_Size (PC) =>
                      Code (I) = Code'Loop_Entry (I)));
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in
                      PC + Cost (T.Head) + 1 .. Natural (Code'Last) =>
                      Read (Code, I) = Read (Code'Loop_Entry, I)));
         end loop;
      end if;
   end Put;

   procedure Preserve (Before, After : Tape; PC, Limit : Address; T : Token) is
   begin
      pragma Assert (PC + Cost (T.Head) <= Limit);
      pragma
        Assert
          (for all I in 1 .. Cost (T.Head) =>
             Read (After, PC + I) = Read (Before, PC + I));
   end Preserve;

   function Number (Code : Tape; First : Positive) return Natural
   is (Natural (Read (Code, First)) * 256 + Natural (Read (Code, First + 1)))
   with Pre => First < Natural'Last, Inline;

   function Bounds (Code : Tape; PC : Address; Tag : Octet) return Multiplier
   is (declare
         Lo : constant Natural :=
           Natural'Min (Max_Repeat, Number (Code, PC + 2));
         Hi : constant Natural :=
           Natural'Min (Unlimited, Number (Code, PC + 4));
       begin
         Multiplier'(Lo, Natural'Max (Lo, Hi), Tag = Reluctant))
   with Inline;

   function Interpret
     (Code : Tape; K : Positive; Q : Multiplier) return Instruction
   is (declare
         Op : constant Opcode :=
           (if Read (Code, K) <= Opcode'Pos (Opcode'Last)
            then Opcode'Val (Read (Code, K))
            else Literal);
       begin
         Instruction'
           (Op,
            (if Op in Literal | Open | Reference
             then Character'Val (Read (Code, K + 1))
             else ASCII.NUL),
            Q))
   with Pre => K < Natural'Last, Inline;

   function Decode (Code : Tape; PC : Address) return Instruction
   is (declare
         Tag : constant Octet := Read (Code, PC + 1);
       begin
         (if Tag >= 32
          then (Literal, Character'Val (Tag), Once)
          elsif Tag in Short_Tag
          then Interpret (Code, PC + 2, Decode_Short (Tag))
          elsif Tag in Greedy | Reluctant
          then Interpret (Code, PC + 6, Bounds (Code, PC, Tag))
          else Interpret (Code, PC + 1, Once)));

   --  The common quantifiers always occupy one prefix byte. Decode
   --  explicit bounds and noncanonical literals normally so even a
   --  truncated tape has the same layout.
   function Inspect (Code : Tape; PC : Address) return Layout is
      Tag   : constant Octet := Read (Code, PC + 1);
      Last  : constant Octet := Opcode'Pos (Opcode'Last);
      Op    : Opcode;
      Extra : Natural range 0 .. 1;
   begin
      if Tag >= 32 then
         return (Literal, 1);
      elsif Tag in 1 .. Last then
         Op := Opcode'Val (Tag);
         Extra := 0;
      elsif Tag in Short_Tag then
         declare
            T : constant Octet := Read (Code, PC + 2);
         begin
            Op := (if T <= Last then Opcode'Val (T) else Literal);
            Extra := 1;
         end;
      else
         declare
            H : constant Instruction := Decode (Code, PC);
         begin
            return (H.Op, Cost (H));
         end;
      end if;
      return
        (Op,
         Extra
         + (case Op is
              when Open | Literal | Reference => 2,
              when Class                      => 33,
              when others                     => 1));
   end Inspect;

   procedure No_References (Code : Tape) is
   begin
      for PC in Address loop
         pragma Assert (Read (Code, PC + 1) /= Opcode'Pos (Reference));
         pragma Assert (Read (Code, PC + 2) /= Opcode'Pos (Reference));
         pragma Assert (Read (Code, PC + 6) /= Opcode'Pos (Reference));
         pragma
           Loop_Invariant
             (for all K in 0 .. PC => Decode (Code, K).Op /= Reference);
      end loop;
   end No_References;

   procedure Lemma_Decode (L, R : Tape; PC : Address) is
   begin
      pragma Assert (Read (L, PC + 1) = Read (R, PC + 1));
      pragma Assert (Read (L, PC + 2) = Read (R, PC + 2));
      pragma Assert (Read (L, PC + 3) = Read (R, PC + 3));
      pragma Assert (Number (L, PC + 2) = Number (R, PC + 2));
      pragma Assert (Number (L, PC + 4) = Number (R, PC + 4));
      pragma
        Assert
          (Bounds (L, PC, Read (L, PC + 1))
             = Bounds (R, PC, Read (R, PC + 1)));
      pragma Assert (Read (L, PC + 6) = Read (R, PC + 6));
      pragma Assert (Read (L, PC + 7) = Read (R, PC + 7));
   end Lemma_Decode;

   procedure Lemma_Member
     (L, R : Tape; PC : Address; H : Instruction; C : Character)
   is
      I : constant Positive :=
        PC + Header_Size (H) + 1 + Character'Pos (C) / 8;
   begin
      pragma Assert (Read (L, I) = Read (R, I));
   end Lemma_Member;

   procedure Lemma_Field (Code : Tape; PC : Address; T : Token; J : Positive)
   is
   begin
      null;
   end Lemma_Field;

   procedure Lemma_Header (Code : Tape; PC : Address; T : Token)
   with
     Ghost => Static,
     Pre   => Valid (T) and then Encoded (Code, PC, T),
     Post  => Decode (Code, PC) = T.Head
   is
      H : constant Instruction := T.Head;
      J : constant Positive := 1 + Prefix_Size (H.Repeat);
   begin
      Lemma_Field (Code, PC, T, 1);
      if Plain (H) then
         pragma Assert (Read (Code, PC + 1) = Character'Pos (H.Arg));
         return;
      end if;
      if Short (H.Repeat) then
         pragma
           Assert (J = 2 and Read (Code, PC + 1) = Encode_Short (H.Repeat));
         pragma Assert (Decode_Short (Encode_Short (H.Repeat)) = H.Repeat);
      elsif H.Repeat /= Once then
         Lemma_Field (Code, PC, T, 2);
         Lemma_Field (Code, PC, T, 3);
         Lemma_Field (Code, PC, T, 4);
         Lemma_Field (Code, PC, T, 5);
         pragma Assert (Number (Code, PC + 2) = H.Repeat.Low);
         pragma Assert (Number (Code, PC + 4) = H.Repeat.High);
         pragma Assert (Bounds (Code, PC, Read (Code, PC + 1)) = H.Repeat);
      end if;
      Lemma_Field (Code, PC, T, J);
      pragma Assert (Read (Code, PC + J) = Opcode'Pos (H.Op));
      if H.Op in Literal | Open | Reference then
         Lemma_Field (Code, PC, T, J + 1);
         pragma Assert (Read (Code, PC + J + 1) = Character'Pos (H.Arg));
      end if;
      pragma Assert (Interpret (Code, PC + J, H.Repeat) = H);
   end Lemma_Header;

   procedure Round_Trip (Code : Tape; PC : Address; T : Token) is
   begin
      Lemma_Header (Code, PC, T);
      if T.Head.Op = Class then
         for C in Character loop
            declare
               B : constant Block := Character'Pos (C) / 8;
            begin
               Lemma_Field (Code, PC, T, Header_Size (T.Head) + B + 1);
               pragma
                 Assert
                   (Read (Code, PC + Header_Size (T.Head) + B + 1)
                      = Octet (T.Bytes (B)));
               pragma
                 Assert (Member (Code, PC, T.Head, C) = Contains (T.Bytes, C));
            end;
            pragma
              Loop_Invariant
                (for all D in Character'First .. C =>
                   Member (Code, PC, T.Head, D) = Contains (T.Bytes, D));
         end loop;
      end if;
   end Round_Trip;
end Spark_Regpat.Codec;
