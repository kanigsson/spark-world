with Brotli.Bit_Readers; use Brotli.Bit_Readers;

package body Brotli.Prefix_Codes
  with SPARK_Mode => On
is

   type Length_Array is array (Symbol) of Code_Length;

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
   end Build;

   procedure Read_Symbol
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Limit    : Alphabet_Size;
      Value    : out Symbol;
      Status   : out Status_Type)
   is
      Code  : Natural := 0;   --  the bits read so far, first bit highest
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
         pragma Loop_Invariant (Position >= Position'Loop_Entry);

         Read (Input, Position, 1, Bit, Status);
         if Status /= OK then
            return;
         end if;
         Code := Code + Bit;

         if Code - First < T.Counts (Len) then
            Value := T.Symbols (T.Offsets (Len) + (Code - First));
            return;
         end if;
         First := 2 * (First + T.Counts (Len));
         Code := 2 * Code;
      end loop;
      Status := Invalid_Symbol;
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
