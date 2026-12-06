with Interfaces;
with Line_Shortest_Scripts;

package body Line_Alignments
  with SPARK_Mode
is
   function Bucket (Key : String; Capacity : Positive) return Positive
   with Post => Bucket'Result <= Capacity
   is
      use Interfaces;
      Hash : Unsigned_32 := 2_166_136_261;
   begin
      for C of Key loop
         Hash := (Hash xor Unsigned_32 (Character'Pos (C))) * 16_777_619;
      end loop;
      return
        1
        + Natural (Long_Long_Integer (Hash) mod Long_Long_Integer (Capacity));
   end Bucket;

   procedure Equal_Through (Key, A, B : String)
   with Ghost, Pre => Key = A and then Key = B, Post => A = B
   is
   begin
      for Offset in 0 .. A'Length - 1 loop
         pragma Assert (A (A'First + Offset) = Key (Key'First + Offset));
         pragma Assert (B (B'First + Offset) = Key (Key'First + Offset));
         pragma
           Loop_Invariant
             (for all J in 0 .. Offset => A (A'First + J) = B (B'First + J));
      end loop;
   end Equal_Through;

   procedure Match_Lines
     (Base, Side : String;
      B, S       : Boundaries;
      Pairs      : out Matches;
      Last       : out Natural)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Line);
      --  Only base lines need a name. Zero denotes any side-only line.
      Head : Sequence (1 .. Natural'Max (1, B'Last)) := [others => 0];
      Link : Sequence (1 .. B'Last) := [others => 0];
      A    : Sequence (1 .. B'Last) := [others => 0];
      T    : Sequence (1 .. S'Last) := [others => 0];

      function Lookup (Key : String; First : Natural) return Natural
      with
        Pre  =>
          Indexed (Base, B)
          and then First <= B'Last
          and then (for all I in Link'Range => Link (I) < I),
        Post =>
          Lookup'Result <= B'Last
          and then (if Lookup'Result /= 0
                    then Line (Base, B, Lookup'Result) = Key)
      is
         I : Natural := First;
      begin
         while I /= 0 loop
            pragma Loop_Invariant (I <= B'Last);
            pragma Loop_Variant (Decreases => I);
            if Line (Base, B, I) = Key then
               return I;
            end if;
            I := Link (I);
         end loop;
         return 0;
      end Lookup;
      procedure Prove_Matches
      with
        Ghost,
        Pre  =>
          Indexed (Base, B)
          and then Indexed (Side, S)
          and then A'First = 1
          and then T'First = 1
          and then A'Last = B'Last
          and then T'Last = S'Last
          and then Pairs'First = 1
          and then Last <= Pairs'Length
          and then Common (A, T, Pairs (1 .. Last), 0, 0, A'Length, T'Length)
          and then (for all J in A'Range =>
                      A (J) in 1 .. B'Last
                      and then Same_Line (Base, B, A (J), Base, B, J))
          and then (for all J in T'Range =>
                      T (J) <= B'Last
                      and then (if T (J) /= 0
                                then Same_Line (Base, B, T (J), Side, S, J))),
        Post =>
          (for all J in 1 .. Last =>
             Same_Line (Base, B, Pairs (J).X, Side, S, Pairs (J).Y))
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Line);
      begin
         for I in 1 .. Last loop
            pragma Assert (A (Pairs (I).X) = T (Pairs (I).Y));
            pragma
              Assert
                (Same_Line (Base, B, A (Pairs (I).X), Base, B, Pairs (I).X));
            pragma
              Assert
                (Same_Line (Base, B, T (Pairs (I).Y), Side, S, Pairs (I).Y));
            Equal_Through
              (Line (Base, B, A (Pairs (I).X)),
               Line (Base, B, Pairs (I).X),
               Line (Side, S, Pairs (I).Y));
            pragma
              Assert (Same_Line (Base, B, Pairs (I).X, Side, S, Pairs (I).Y));
            pragma
              Loop_Invariant
                (for all J in 1 .. I =>
                   Same_Line (Base, B, Pairs (J).X, Side, S, Pairs (J).Y));
         end loop;
      end Prove_Matches;
   begin
      for I in A'Range loop
         pragma Loop_Invariant (for all J in Head'Range => Head (J) < I);
         pragma Loop_Invariant (for all J in Link'Range => Link (J) < J);
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                A (J) in 1 .. B'Last
                and then Same_Line (Base, B, A (J), Base, B, J));
         declare
            Key : constant String := Line (Base, B, I);
            H   : constant Positive := Bucket (Key, Head'Length);
         begin
            A (I) := Lookup (Key, Head (H));
            if A (I) = 0 then
               Link (I) := Head (H);
               Head (H) := I;
               A (I) := I;
            end if;
         end;
      end loop;
      for I in T'Range loop
         T (I) :=
           Lookup
             (Line (Side, S, I),
              Head (Bucket (Line (Side, S, I), Head'Length)));
         pragma
           Assert (if T (I) /= 0 then Same_Line (Base, B, T (I), Side, S, I));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                T (J) <= B'Last
                and then (if T (J) /= 0
                          then Same_Line (Base, B, T (J), Side, S, J)));
      end loop;
      Line_Shortest_Scripts.Optimal_Matches (A, T, 64, Pairs, Last);
      Prove_Matches;
   end Match_Lines;
end Line_Alignments;
