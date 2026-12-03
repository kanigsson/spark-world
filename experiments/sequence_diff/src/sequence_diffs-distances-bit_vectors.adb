with Interfaces;

package body Sequence_Diffs.Distances.Bit_Vectors
  with SPARK_Mode
is
   use type Word;

   function Find (T : Dictionary; Key : Symbol) return Slot
   with
     Post =>
       Find'Result <= T.Used
       and then (if Find'Result > 0
                 then T.Keys (Find'Result) = Key
                 else (for all E in 1 .. T.Used => T.Keys (E) /= Key))
   is
   begin
      for E in 1 .. T.Used loop
         if T.Keys (E) = Key then
            return E;
         end if;
         pragma Loop_Invariant (for all J in 1 .. E => T.Keys (J) /= Key);
      end loop;
      return 0;
   end Find;

   function Make_Mask
     (A : Sequence; Block : Positive; Key : Symbol) return Word
   with
     Pre  => A'Length <= Max_Length and then Block <= Block_Count (A'Length),
     Post =>
       (for all K in 0 .. Size (A, Block) - 1 =>
          Bit (Make_Mask'Result, K) = (Item (A, Block, K) = Key))
   is
      Mask : Word := 0;
   begin
      for K in 0 .. Size (A, Block) - 1 loop
         if Item (A, Block, K) = Key then
            Mask := Mask or Interfaces.Shift_Left (1, K);
         end if;
         pragma
           Loop_Invariant
             (for all J in Bit_Index =>
                Bit (Mask, J) = (J <= K and then Item (A, Block, J) = Key));
      end loop;
      return Mask;
   end Make_Mask;

   procedure Build (A : Sequence; Block : Positive; T : out Dictionary)
   with
     Pre  => A'Length <= Max_Length and then Block <= Block_Count (A'Length),
     Post => Represents (A, Block, T)
   is
      Slots : array (Bit_Index) of Slot := [others => 0]
      with Ghost;
      E     : Slot;
   begin
      T := (others => <>);
      for K in 0 .. Size (A, Block) - 1 loop
         pragma Loop_Invariant (T.Used <= K);
         pragma
           Loop_Invariant
             (for all J in 0 .. K - 1 =>
                Slots (J) in 1 .. T.Used
                and then T.Keys (Slots (J)) = Item (A, Block, J));
         pragma
           Loop_Invariant
             (for all N in 1 .. T.Used =>
                (for all J in 0 .. Size (A, Block) - 1 =>
                   Bit (T.Bits (N), J) = (Item (A, Block, J) = T.Keys (N))));
         E := Find (T, Item (A, Block, K));
         if E = 0 then
            T.Used := T.Used + 1;
            E := T.Used;
            T.Keys (E) := Item (A, Block, K);
            T.Bits (E) := Make_Mask (A, Block, T.Keys (E));
         end if;
         Slots (K) := E;
      end loop;
   end Build;

   function Compile (A : Sequence) return Pattern is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Represents);
   begin
      return P : Pattern (A'Length, Block_Count (A'Length)) do
         P.Input := A;
         for K in P.Table'Range loop
            Build (P.Input, K, P.Table (K));
            pragma
              Loop_Invariant
                (for all J in 1 .. K => Represents (P.Input, J, P.Table (J)));
         end loop;
      end return;
   end Compile;

   function Equal_Mask
     (A : Sequence; Block : Positive; T : Dictionary; Key : Symbol) return Word
   with
     Pre  =>
       A'Length <= Max_Length
       and then Block <= Block_Count (A'Length)
       and then Represents (A, Block, T),
     Post =>
       (for all K in 0 .. Size (A, Block) - 1 =>
          Bit (Equal_Mask'Result, K) = (Item (A, Block, K) = Key))
   is
      E : constant Slot := Find (T, Key);
   begin
      return (if E = 0 then 0 else T.Bits (E));
   end Equal_Mask;

   function Distance (P : Pattern; B : Sequence) return Natural is
      N : constant Count := P.Input'Length;
      M : constant Count := B'Length;
      function D (I, J : Count) return Natural
      is (Optimum (P.Input, B, I, J, Levenshtein))
      with Ghost, Pre => In_Range (P.Input, B) and then I <= N and then J <= M;
      function Column
        (Block : Positive; J : Count; S : Differences) return Boolean
      is (Disjoint (S)
          and then (for all K in 0 .. Size (P.Input, Block) - 1 =>
                      At_Bit (S, K)
                      = D (Offset (Block) + K + 1, J)
                        - D (Offset (Block) + K, J)))
      with
        Ghost,
        Pre =>
          In_Range (P.Input, B)
          and then Block <= Block_Count (N)
          and then J <= M;

      procedure Column_Step
        (Block, J                   : Positive;
         Previous, Next, Horizontal : Differences;
         Mask                       : Word;
         Incoming                   : Difference)
      with
        Ghost,
        Pre  =>
          In_Range (P.Input, B)
          and then Block <= Block_Count (N)
          and then J <= M
          and then Column (Block, J - 1, Previous)
          and then Disjoint (Next)
          and then Incoming = D (Offset (Block), J) - D (Offset (Block), J - 1)
          and then (for all K in 0 .. Size (P.Input, Block) - 1 =>
                      Bit (Mask, K)
                      = (Item (P.Input, Block, K) = B (B'First + (J - 1))))
          and then (for all K in Bit_Index =>
                      At_Bit (Horizontal, K)
                      = Cell
                          (At_Bit (Previous, K),
                           (if K = 0
                            then Incoming
                            else At_Bit (Horizontal, K - 1)),
                           Bit (Mask, K))
                        - At_Bit (Previous, K)
                      and then At_Bit (Next, K)
                               = Cell
                                   (At_Bit (Previous, K),
                                    (if K = 0
                                     then Incoming
                                     else At_Bit (Horizontal, K - 1)),
                                    Bit (Mask, K))
                                 - (if K = 0
                                    then Incoming
                                    else At_Bit (Horizontal, K - 1))),
        Post =>
          Column (Block, J, Next)
          and then At_Bit (Horizontal, Size (P.Input, Block) - 1)
                   = D (Offset (Block) + Size (P.Input, Block), J)
                     - D (Offset (Block) + Size (P.Input, Block), J - 1)
      is
         I    : Count;
         In_H : Difference;
      begin
         for K in 0 .. Size (P.Input, Block) - 1 loop
            I := Offset (Block) + K + 1;
            In_H := (if K = 0 then Incoming else At_Bit (Horizontal, K - 1));
            pragma Assert (In_H = D (I - 1, J) - D (I - 1, J - 1));
            pragma
              Assert
                (D (I, J)
                   = D (I - 1, J - 1)
                     + Cell (At_Bit (Previous, K), In_H, Bit (Mask, K)));
            pragma
              Loop_Invariant
                (At_Bit (Horizontal, K)
                   = D (Offset (Block) + K + 1, J)
                     - D (Offset (Block) + K + 1, J - 1));
            pragma
              Loop_Invariant
                (for all L in 0 .. K =>
                   At_Bit (Next, L)
                   = D (Offset (Block) + L + 1, J)
                     - D (Offset (Block) + L, J));
         end loop;
      end Column_Step;
      procedure Initial (K : Positive)
      with
        Ghost,
        Pre  => In_Range (P.Input, B) and then K <= Block_Count (N),
        Post => Column (K, 0, (Word'Last, 0))
      is
      begin
         null;
      end Initial;

      procedure Disjoint_Column (K : Positive; J : Count; S : Differences)
      with
        Ghost,
        Pre  =>
          In_Range (P.Input, B)
          and then K <= Block_Count (N)
          and then J <= M
          and then Column (K, J, S),
        Post => Disjoint (S)
      is
      begin
         null;
      end Disjoint_Column;
      function Scan return Natural
      with
        Pre  => Ready (P) and then B'Length <= Max_Length,
        Post => Scan'Result = D (N, M)
      is
         pragma
           Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Column);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Represents);
         type Block_States is array (Positive range <>) of Differences;
         States : Block_States (1 .. P.Blocks) := [others => (Word'Last, 0)];
         Value  : Natural := N;
         Carry  : Difference;
         H, V   : Differences;

      begin
         if N = 0 then
            return M;
         end if;
         for K in States'Range loop
            Initial (K);
            pragma
              Loop_Invariant
                (for all L in 1 .. K => Column (L, 0, States (L)));
         end loop;
         for J in 1 .. M loop
            pragma
              Loop_Invariant
                (for all K in States'Range => Column (K, J - 1, States (K)));
            pragma Loop_Invariant (Value = D (N, J - 1));
            Carry := 1;
            for K in States'Range loop
               pragma
                 Loop_Invariant
                   (for all L in K .. States'Last =>
                      Column (L, J - 1, States (L)));
               pragma
                 Loop_Invariant
                   (for all L in 1 .. K - 1 => Column (L, J, States (L)));
               pragma
                 Loop_Invariant
                   (Carry = D (Offset (K), J) - D (Offset (K), J - 1));
               declare
                  Mask : constant Word :=
                    Equal_Mask
                      (P.Input, K, P.Table (K), B (B'First + (J - 1)));
               begin
                  Disjoint_Column (K, J - 1, States (K));
                  Update (States (K), Mask, Carry, V, H);
                  Column_Step (K, J, States (K), V, H, Mask, Carry);
               end;
               States (K) := V;
               Carry := At_Bit (H, Size (P.Input, K) - 1);
               pragma
                 Assert
                   (Carry
                      = D (Offset (K) + Size (P.Input, K), J)
                        - D (Offset (K) + Size (P.Input, K), J - 1));
            end loop;
            Value := Value + Carry;
         end loop;
         return Value;
      end Scan;
   begin
      return Scan;
   end Distance;
end Sequence_Diffs.Distances.Bit_Vectors;
