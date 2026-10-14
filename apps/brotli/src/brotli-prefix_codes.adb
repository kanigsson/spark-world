with Interfaces;
with Brotli.Bit_Readers; use Brotli.Bit_Readers;

package body Brotli.Prefix_Codes
  with SPARK_Mode => On
is

   use type Interfaces.Unsigned_64;

   type Length_Array is array (Symbol) of Code_Length;

   procedure Lemma_Empty_Valid (T : Tree; Limit : Alphabet_Size) is null;

   procedure Clear (T : in out Tree) is
   begin
      T.Single := False;
      T.Num := 0;
      T.Counts := [others => 0];
      T.Offsets := [others => 0];
   end Clear;

   --  The single-symbol code: S, in zero bits.
   procedure Make_Single (S : Symbol; Limit : Alphabet_Size; T : out Tree)
   with Global => null, Pre => S < Limit, Post => Valid (T, Limit);

   procedure Make_Single (S : Symbol; Limit : Alphabet_Size; T : out Tree) is
      --  Limit is the alphabet the contract states validity over.
      pragma Unreferenced (Limit);
   begin
      T := (Single => True, Num => 1, others => <>);
      T.Symbols (0) := S;
      T.Counts (1) := 1;
   end Make_Single;

   --  The low Width bits of Code in the opposite order: a canonical code is
   --  numbered first bit highest, and the input delivers it first bit lowest.
   function Reversed (Code : Natural; Width : Code_Length) return Natural
   with Global => null, Post => Reversed'Result < Pow2 (Width);

   function Reversed (Code : Natural; Width : Code_Length) return Natural is
      C : Natural := Code;
      R : Natural := 0;
   begin
      for K in 1 .. Width loop
         pragma Loop_Invariant (R < Pow2 (K - 1));
         R := 2 * R + C mod 2;
         C := C / 2;
      end loop;
      return R;
   end Reversed;

   --  Fill the lookup table of a tree whose canonical form is built.
   --
   --  Codes are numbered as the walk numbers them, each length's first code
   --  being twice one past the last code of the length before. A code no
   --  longer than the root has its entry at every root index it begins. A
   --  longer code goes in the second-level table its first Root_Bits bits
   --  link to, which is made as wide as the longest code sharing those bits.
   --
   --  A code that does not fit in its length can only come from lengths over
   --  the code space, which the readers reject; numbering stops there. A
   --  second-level table that does not fit in what is left of Sub is not
   --  made. Either way the entries not filled stay zero, for the walk.
   procedure Fill_Table (T : in out Tree; Limit : Alphabet_Size)
   with
     Global => null,
     Pre    => Canonical_OK (T, Limit),
     Post   => Valid (T, Limit);

   procedure Fill_Table (T : in out Tree; Limit : Alphabet_Size) is
      --  The longest code each root index begins, among those longer than
      --  the root.
      Longest : array (Root_Index) of Code_Length := [others => 0];

      Code       : Natural := 0;
      Long_First : Natural;   --  where numbering resumes past the root
      Numbered   : Boolean := True;
      Next       : Natural := 0;   --  the first free entry of Sub
      Rev        : Natural;
      P          : Root_Index;
      Bits       : Natural;
      J          : Natural;
   begin
      T.Root := [others => 0];
      T.Sub := [others => 0];

      --  The short codes, straight into the root.
      Short :
      for L in 1 .. Root_Bits loop
         pragma Loop_Invariant (Code <= Pow2 (L - 1));
         pragma Loop_Invariant (Canonical_OK (T, Limit));
         pragma Loop_Invariant (Root_OK (T, Limit) and then Sub_OK (T, Limit));
         pragma
           Loop_Invariant (for all K in Root_Index => T.Root (K) < Link_Base);
         Code := 2 * Code;
         for I in 0 .. T.Counts (L) - 1 loop
            pragma Loop_Invariant (Code = Code'Loop_Entry + I);
            pragma Loop_Invariant (Code <= Pow2 (L));
            pragma Loop_Invariant (Canonical_OK (T, Limit));
            pragma
              Loop_Invariant (Root_OK (T, Limit) and then Sub_OK (T, Limit));
            pragma
              Loop_Invariant
                (for all K in Root_Index => T.Root (K) < Link_Base);
            if Code >= Pow2 (L) then
               Numbered := False;
               exit Short;
            end if;
            J := Reversed (Code, L);
            while J < 2**Root_Bits loop
               pragma Loop_Invariant (Canonical_OK (T, Limit));
               pragma
                 Loop_Invariant
                   (Root_OK (T, Limit) and then Sub_OK (T, Limit));
               pragma
                 Loop_Invariant
                   (for all K in Root_Index => T.Root (K) < Link_Base);
               pragma Loop_Variant (Increases => J);
               T.Root (J) := L * Entry_Scale + T.Symbols (T.Offsets (L) + I);
               J := J + Pow2 (L);
            end loop;
            Code := Code + 1;
         end loop;
      end loop Short;

      if not Numbered then
         return;
      end if;
      Long_First := Code;

      --  The long codes, a first time: which root index each begins.
      Code := Long_First;
      Scan :
      for L in Root_Bits + 1 .. Max_Code_Length loop
         pragma Loop_Invariant (Code <= Pow2 (L - 1));
         Code := 2 * Code;
         for I in 0 .. T.Counts (L) - 1 loop
            pragma Loop_Invariant (Code = Code'Loop_Entry + I);
            pragma Loop_Invariant (Code <= Pow2 (L));
            exit Scan when Code >= Pow2 (L);
            Longest (Reversed (Code, L) mod 2**Root_Bits) := L;
            Code := Code + 1;
         end loop;
      end loop Scan;

      --  A second-level table for each root index that begins a long code.
      for K in Root_Index loop
         pragma Loop_Invariant (Next <= Sub_Size);
         pragma Loop_Invariant (Canonical_OK (T, Limit));
         pragma Loop_Invariant (Root_OK (T, Limit) and then Sub_OK (T, Limit));
         if Longest (K) > Root_Bits and then T.Root (K) = 0 then
            Bits := Longest (K) - Root_Bits;
            if Pow2 (Bits) <= Sub_Size - Next then
               T.Root (K) := Link_Base + Bits * Entry_Scale + Next;
               Next := Next + Pow2 (Bits);
            end if;
         end if;
      end loop;

      --  The long codes again, into the tables just made.
      Code := Long_First;
      Fill :
      for L in Root_Bits + 1 .. Max_Code_Length loop
         pragma Loop_Invariant (Code <= Pow2 (L - 1));
         pragma Loop_Invariant (Canonical_OK (T, Limit));
         pragma Loop_Invariant (Root_OK (T, Limit) and then Sub_OK (T, Limit));
         Code := 2 * Code;
         for I in 0 .. T.Counts (L) - 1 loop
            pragma Loop_Invariant (Code = Code'Loop_Entry + I);
            pragma Loop_Invariant (Code <= Pow2 (L));
            pragma Loop_Invariant (Canonical_OK (T, Limit));
            pragma
              Loop_Invariant (Root_OK (T, Limit) and then Sub_OK (T, Limit));
            exit Fill when Code >= Pow2 (L);
            Rev := Reversed (Code, L);
            P := Rev mod 2**Root_Bits;
            if T.Root (P) >= Link_Base
              and then L - Root_Bits <= Link_Bits (T.Root (P))
            then
               Bits := Link_Bits (T.Root (P));
               J := Rev / 2**Root_Bits;
               while J < Pow2 (Bits) loop
                  pragma Loop_Invariant (Canonical_OK (T, Limit));
                  pragma
                    Loop_Invariant
                      (Root_OK (T, Limit) and then Sub_OK (T, Limit));
                  pragma Loop_Variant (Increases => J);
                  T.Sub (Link_Offset (T.Root (P)) + J) :=
                    L * Entry_Scale + T.Symbols (T.Offsets (L) + I);
                  J := J + Pow2 (L - Root_Bits);
               end loop;
            end if;
            Code := Code + 1;
         end loop;
      end loop Fill;
   end Fill_Table;

   --  The canonical code with the given lengths: the symbols of each length
   --  in increasing order, the lengths in increasing order.
   --
   --  The guard on I is defensive. Each symbol has one length, so the passes
   --  together place at most Limit symbols, but saying so takes a count of
   --  the lengths seen so far that nothing else here needs; the guard returns
   --  a status instead, and no input reaches it.
   procedure Build
     (Lengths : Length_Array;
      Limit   : Alphabet_Size;
      T       : out Tree;
      Status  : out Status_Type)
   with Global => null, Post => Valid (T, Limit);

   procedure Build
     (Lengths : Length_Array;
      Limit   : Alphabet_Size;
      T       : out Tree;
      Status  : out Status_Type)
   is
      I : Symbol_Count := 0;
   begin
      T := (others => <>);
      Status := OK;
      for L in Nonzero_Length loop
         T.Offsets (L) := I;
         for S in 0 .. Limit - 1 loop
            if Lengths (S) = L then
               if I = Limit then
                  T := (others => <>);
                  Status := Invalid_Prefix_Code;
                  return;
               end if;
               T.Symbols (I) := S;
               I := I + 1;
            end if;
            pragma Loop_Invariant (I <= Limit);
            pragma Loop_Invariant (T.Offsets (L) <= I);
            pragma Loop_Invariant (T.Offsets = T.Offsets'Loop_Entry);
            pragma Loop_Invariant (T.Counts = T.Counts'Loop_Entry);
            pragma
              Loop_Invariant
                (for all K in 0 .. I - 1 => T.Symbols (K) < Limit);
         end loop;
         T.Counts (L) := I - T.Offsets (L);
         pragma Loop_Invariant (I <= Limit);
         pragma
           Loop_Invariant
             (for all M in 1 .. L =>
                T.Offsets (M) <= I and then T.Counts (M) <= I - T.Offsets (M));
         pragma
           Loop_Invariant
             (for all M in L + 1 .. Max_Code_Length =>
                T.Offsets (M) = 0 and then T.Counts (M) = 0);
         pragma
           Loop_Invariant (for all K in 0 .. I - 1 => T.Symbols (K) < Limit);
      end loop;
      T.Num := I;
      Fill_Table (T, Limit);
   end Build;

   --  Decode one symbol with T by walking its canonical form a length at a
   --  time, on the bits W holds from Position on: the single-symbol code, an
   --  index the table left at zero, and the cleared tree.
   procedure Walk_Symbol
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Limit    : Alphabet_Size;
      W        : Interfaces.Unsigned_64;
      Value    : out Symbol;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Valid (T, Limit),
     Post   =>
       Status in OK | Truncated_Input | Invalid_Symbol
       and then Value < Limit
       and then Position >= Position'Old;

   procedure Walk_Symbol
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Limit    : Alphabet_Size;
      W        : Interfaces.Unsigned_64;
      Value    : out Symbol;
      Status   : out Status_Type)
   is
      Code  : Natural := 0;   --  the bits walked so far, first bit highest
      First : Natural := 0;   --  the first code of the current length
      Bit   : Natural;

      --  Limit is the alphabet the contract bounds the result by.
      pragma Unreferenced (Limit);
   begin
      Value := 0;
      if T.Single then
         Value := T.Symbols (0);
         Status := OK;
         return;
      end if;

      for Len in Nonzero_Length loop
         pragma Loop_Invariant (First <= Code);
         pragma Loop_Invariant (Code <= Pow2 (Len) - 2);

         Bit := Natural (Interfaces.Shift_Right (W, Len - 1) and 1);
         Code := Code + Bit;

         if Code - First < T.Counts (Len) then
            if Fits (Input, Position, Len) then
               Value := T.Symbols (T.Offsets (Len) + (Code - First));
               Position := Position + Len;
               Status := OK;
            else
               Status := Truncated_Input;
            end if;
            return;
         end if;
         First := 2 * (First + T.Counts (Len));
         Code := 2 * Code;
      end loop;

      --  No code matched. Reading bit by bit would have run out of input
      --  first if the fifteen bits are not all there.
      Status :=
        (if Fits (Input, Position, Max_Code_Length)
         then Invalid_Symbol
         else Truncated_Input);
   end Walk_Symbol;

   procedure Read_Symbol
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Limit    : Alphabet_Size;
      Value    : out Symbol;
      Status   : out Status_Type)
   is
      --  The bits the code is in, first bit lowest. Past the end of Input
      --  they read as zero, so a code is accepted only once Fits says its
      --  length is really there.
      W : constant Interfaces.Unsigned_64 := Window (Input, Position);
      E : Table_Entry;
   begin
      if T.Num > 0 and then not T.Single then
         E := T.Root (Natural (W and (2**Root_Bits - 1)));
         if E >= Link_Base then
            declare
               Mask  : constant Interfaces.Unsigned_64 :=
                 Interfaces.Unsigned_64 (Pow2 (Link_Bits (E))) - 1;
               Field : constant Interfaces.Unsigned_64 :=
                 Interfaces.Shift_Right (W, Root_Bits) and Mask;
            begin
               pragma Assert (Field <= Mask);
               E := T.Sub (Link_Offset (E) + Natural (Field));
            end;
         end if;
         if E >= Entry_Scale then
            Value := E mod Entry_Scale;
            if Fits (Input, Position, E / Entry_Scale) then
               Position := Position + E / Entry_Scale;
               Status := OK;
            else
               Status := Truncated_Input;
            end if;
            return;
         end if;
      end if;
      Walk_Symbol (Input, Position, T, Limit, W, Value, Status);
   end Read_Symbol;

   --  The fixed variable-length code of the code-length code lengths
   --  (section 3.5): 00 -> 0, 01 -> 4, 10 -> 3, 110 -> 2, 1110 -> 1,
   --  1111 -> 5, written here in the order the bits arrive.
   procedure Read_Length_Code_Length
     (Input    : Byte_Array;
      Position : in out Natural;
      Value    : out Natural;
      Status   : out Status_Type)
   with Global => null, Post => Value <= 5 and then Position >= Position'Old;

   procedure Read_Length_Code_Length
     (Input    : Byte_Array;
      Position : in out Natural;
      Value    : out Natural;
      Status   : out Status_Type)
   is
      Bits : Natural;
   begin
      Value := 0;
      Read (Input, Position, 2, Bits, Status);
      if Status /= OK then
         return;
      end if;
      case Bits is
         when 0      =>
            Value := 0;

         when 1      =>
            Value := 4;

         when 2      =>
            Value := 3;

         when others =>
            Read (Input, Position, 1, Bits, Status);
            if Status /= OK then
               return;
            end if;
            if Bits = 0 then
               Value := 2;
            else
               Read (Input, Position, 1, Bits, Status);
               if Status /= OK then
                  return;
               end if;
               Value := (if Bits = 0 then 1 else 5);
            end if;
      end case;
   end Read_Length_Code_Length;

   --  The order in which the code-length code lengths are stored.
   Length_Code_Order : constant array (0 .. 17) of Natural range 0 .. 17 :=
     [1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15];

   procedure Read_Simple_Code
     (Input    : Byte_Array;
      Position : in out Natural;
      Limit    : Alphabet_Size;
      T        : out Tree;
      Status   : out Status_Type)
   with
     Global => null,
     Post   => Valid (T, Limit) and then Position >= Position'Old;

   procedure Read_Simple_Code
     (Input    : Byte_Array;
      Position : in out Natural;
      Limit    : Alphabet_Size;
      T        : out Tree;
      Status   : out Status_Type)
   is
      Width   : Field_Width := 1;
      NSym    : Natural;
      Select4 : Natural;
      S       : array (1 .. 4) of Symbol := [others => 0];
      Value   : Natural;
      Lengths : Length_Array := [others => 0];
   begin
      T := (others => <>);

      --  ALPHABET_BITS: the width that holds every symbol below Limit.
      while Pow2 (Width) < Limit loop
         pragma Loop_Invariant (Width <= 10);
         pragma Loop_Variant (Increases => Width);
         Width := Width + 1;
      end loop;

      Read (Input, Position, 2, NSym, Status);
      if Status /= OK then
         return;
      end if;
      NSym := NSym + 1;

      for K in 1 .. NSym loop
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         pragma Loop_Invariant (for all J in 1 .. K - 1 => S (J) < Limit);
         Read (Input, Position, Width, Value, Status);
         if Status /= OK then
            return;
         end if;
         if Value >= Limit then
            Status := Invalid_Simple_Code;
            return;
         end if;
         S (K) := Value;
      end loop;

      for K in 1 .. NSym loop
         for J in K + 1 .. NSym loop
            if S (K) = S (J) then
               Status := Invalid_Simple_Code;
               return;
            end if;
         end loop;
      end loop;

      case NSym is
         when 1      =>
            Make_Single (S (1), Limit, T);
            return;

         when 2      =>
            Lengths (S (1)) := 1;
            Lengths (S (2)) := 1;

         when 3      =>
            Lengths (S (1)) := 1;
            Lengths (S (2)) := 2;
            Lengths (S (3)) := 2;

         when others =>
            Read (Input, Position, 1, Select4, Status);
            if Status /= OK then
               return;
            end if;
            if Select4 = 0 then
               Lengths (S (1)) := 2;
               Lengths (S (2)) := 2;
               Lengths (S (3)) := 2;
               Lengths (S (4)) := 2;
            else
               Lengths (S (1)) := 1;
               Lengths (S (2)) := 2;
               Lengths (S (3)) := 3;
               Lengths (S (4)) := 3;
            end if;
      end case;

      Build (Lengths, Limit, T, Status);
   end Read_Simple_Code;

   procedure Read_Complex_Code
     (Input    : Byte_Array;
      Position : in out Natural;
      Limit    : Alphabet_Size;
      Skip     : Natural;
      T        : out Tree;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Skip <= 3,
     Post   => Valid (T, Limit) and then Position >= Position'Old;

   procedure Read_Complex_Code
     (Input    : Byte_Array;
      Position : in out Natural;
      Limit    : Alphabet_Size;
      Skip     : Natural;
      T        : out Tree;
      Status   : out Status_Type)
   is
      Code_Length_Limit : constant Alphabet_Size := 18;

      CL_Lengths : Length_Array := [others => 0];
      CL_Tree    : Tree;
      Space      : Integer := 32;
      Num_Codes  : Natural := 0;
      Last_Code  : Natural range 0 .. 17 := 0;
      V          : Natural;

      Lengths    : Length_Array := [others => 0];
      Sym        : Symbol_Count := 0;
      Prev_Len   : Nonzero_Length := 8;
      Repeat     : Natural := 0;
      Repeat_Len : Code_Length := 0;
      Old_Repeat : Natural;
      Extra      : Natural;
      Delta_Sym  : Natural;
      C          : Symbol;
   begin
      T := (others => <>);

      --  The code-length code: up to 18 lengths of 0 .. 5 in a fixed order,
      --  stopping once they fill the code space.
      for I in Skip .. 17 loop
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         pragma Loop_Invariant (Space > 0 and then Num_Codes <= I);
         Read_Length_Code_Length (Input, Position, V, Status);
         if Status /= OK then
            return;
         end if;
         CL_Lengths (Length_Code_Order (I)) := V;
         if V /= 0 then
            Space := Space - 32 / Pow2 (V);
            Num_Codes := Num_Codes + 1;
            Last_Code := Length_Code_Order (I);
            exit when Space <= 0;
         end if;
      end loop;

      if Num_Codes = 1 then
         Make_Single (Last_Code, Code_Length_Limit, CL_Tree);
      elsif Space /= 0 then
         Status := Invalid_Prefix_Code;
         return;
      else
         Build (CL_Lengths, Code_Length_Limit, CL_Tree, Status);
         if Status /= OK then
            return;
         end if;
      end if;

      --  The code lengths themselves, with the repeat codes 16 and 17, until
      --  the alphabet is exhausted or the code space is full.
      Space := 32_768;
      while Sym < Limit and then Space > 0 loop
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         pragma Loop_Invariant (Repeat <= Sym);
         pragma Loop_Invariant (Repeat = 0 or else Repeat >= 3);
         pragma Loop_Invariant (Space <= 32_768);
         pragma Loop_Invariant (Space >= -32_768 * Max_Alphabet);
         pragma Loop_Variant (Increases => Sym);

         Read_Symbol (Input, Position, CL_Tree, Code_Length_Limit, C, Status);
         if Status /= OK then
            return;
         end if;

         if C < 16 then
            Repeat := 0;
            Lengths (Sym) := C;
            Sym := Sym + 1;
            if C /= 0 then
               Prev_Len := C;
               Space := Space - 32_768 / Pow2 (C);
            end if;
         else
            Extra := C - 14;
            declare
               New_Len : constant Code_Length :=
                 (if C = 16 then Prev_Len else 0);
            begin
               if Repeat_Len /= New_Len then
                  Repeat := 0;
                  Repeat_Len := New_Len;
               end if;
            end;
            Old_Repeat := Repeat;
            if Repeat > 0 then
               Repeat := (Repeat - 2) * Pow2 (Extra);
            end if;
            Read (Input, Position, Extra, V, Status);
            if Status /= OK then
               return;
            end if;
            Repeat := Repeat + V + 3;
            Delta_Sym := Repeat - Old_Repeat;
            if Delta_Sym > Limit - Sym then
               Status := Invalid_Code_Lengths;
               return;
            end if;
            for K in Sym .. Sym + Delta_Sym - 1 loop
               Lengths (K) := Repeat_Len;
            end loop;
            Sym := Sym + Delta_Sym;
            if Repeat_Len /= 0 then
               Space := Space - Delta_Sym * Pow2 (15 - Repeat_Len);
            end if;
         end if;
      end loop;

      if Space /= 0 then
         Status := Invalid_Prefix_Code;
         return;
      end if;
      Build (Lengths, Limit, T, Status);
   end Read_Complex_Code;

   procedure Read_Code
     (Input    : Byte_Array;
      Position : in out Natural;
      Limit    : Alphabet_Size;
      T        : out Tree;
      Status   : out Status_Type)
   is
      HSkip : Natural;
   begin
      T := (others => <>);
      Read (Input, Position, 2, HSkip, Status);
      if Status /= OK then
         return;
      end if;
      if HSkip = 1 then
         Read_Simple_Code (Input, Position, Limit, T, Status);
      else
         Read_Complex_Code (Input, Position, Limit, HSkip, T, Status);
      end if;
   end Read_Code;

end Brotli.Prefix_Codes;
