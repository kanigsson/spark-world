with Ada.Unchecked_Deallocation;

package body Sequence_Diffs.Distances.Subsequences
  with SPARK_Mode
is
   function Cost (A, B : Sequence; X, Y, I, J : Count) return Natural
   is (Cost_Between (A, B, X, Y, I, J, Insert_Delete))
   with
     Ghost,
     Pre  =>
       In_Range (A, B) and then I in X .. A'Length and then J in Y .. B'Length,
     Post => Cost'Result in abs ((I - X) - (J - Y)) .. (I - X) + (J - Y);

   --  An existing path can always be extended with single-element edits.
   procedure Skip (A, B : Sequence; X, Y, U, V, I, J : Count)
   with
     Ghost,
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then U in X .. I
       and then I <= A'Length
       and then V in Y .. J
       and then J <= B'Length,
     Post   =>
       Cost (A, B, X, Y, I, J) <= Cost (A, B, X, Y, U, V) + (I - U) + (J - V)
   is
   begin
      for K in U + 1 .. I loop
         pragma
           Loop_Invariant
             (Cost (A, B, X, Y, K - 1, V)
                <= Cost (A, B, X, Y, U, V) + (K - 1 - U));
         pragma
           Assert (Cost (A, B, X, Y, K, V) <= Cost (A, B, X, Y, K - 1, V) + 1);
      end loop;
      for K in V + 1 .. J loop
         pragma
           Loop_Invariant
             (Cost (A, B, X, Y, I, K - 1)
                <= Cost (A, B, X, Y, U, V) + (I - U) + (K - 1 - V));
         pragma
           Assert (Cost (A, B, X, Y, I, K) <= Cost (A, B, X, Y, I, K - 1) + 1);
      end loop;
   end Skip;

   procedure Lemma_Length_Bound
     (A, B : Sequence; List : Matches; X, Y, I, J : Count)
   is
      U : Count := X;
      V : Count := Y;
   begin
      for K in List'Range loop
         pragma Loop_Invariant (U in X .. I and then V in Y .. J);
         pragma
           Loop_Invariant
             (if K > List'First
                then U = List (K - 1).X and then V = List (K - 1).Y);
         pragma Loop_Invariant (if K = List'First then U = X and then V = Y);
         pragma
           Loop_Invariant
             (Cost (A, B, X, Y, U, V) + 2 * (K - List'First)
                <= (U - X) + (V - Y));
         Skip (A, B, X, Y, U, V, List (K).X - 1, List (K).Y - 1);
         U := List (K).X;
         V := List (K).Y;
         pragma
           Assert (Cost (A, B, X, Y, U, V) <= Cost (A, B, X, Y, U - 1, V - 1));
      end loop;
      Skip (A, B, X, Y, U, V, I, J);
   end Lemma_Length_Bound;

   --  Propagate the crossing column of an optimal path from the middle row.
   --  The row goes out of scope before either recursive reconstruction.
   function Split (A, B : Sequence; X, Y, I, J, Middle : Count) return Count
   with
     Pre  =>
       In_Range (A, B)
       and then Middle in X + 1 .. I - 1
       and then I <= A'Length
       and then J in Y .. B'Length,
     Post =>
       Split'Result in Y .. J
       and then Cost (A, B, X, Y, Middle, Split'Result)
                + Cost (A, B, Middle, Split'Result, I, J)
                <= Cost (A, B, X, Y, I, J)
   is
      type Cell is record
         Distance : Natural;
         Cut      : Count;
      end record;
      function Good (C : Cell; U, V : Count) return Boolean
      is (C.Distance = Cost (A, B, X, Y, U, V)
          and then (if U >= Middle
                    then
                      C.Cut in Y .. V
                      and then Cost (A, B, X, Y, Middle, C.Cut)
                               + Cost (A, B, Middle, C.Cut, U, V)
                               <= C.Distance))
      with
        Ghost,
        Pre =>
          In_Range (A, B)
          and then Middle in X + 1 .. I - 1
          and then I <= A'Length
          and then J <= B'Length
          and then U in X .. I
          and then V in Y .. J;
      type Cells is array (Count range <>) of Cell;
      type Row_Ref is access Cells;
      procedure Free is new Ada.Unchecked_Deallocation (Cells, Row_Ref);
      Row                         : Row_Ref := new Cells'(Y .. J => (0, 0));
      Diagonal, Above, Left, Next : Cell;
      Paired                      : Natural;
   begin
      for V in Y .. J loop
         Row (V) := (V - Y, Y);
         pragma Loop_Invariant (for all K in Y .. V => Good (Row (K), X, K));
      end loop;
      for U in X + 1 .. I loop
         pragma
           Loop_Invariant (for all K in Y .. J => Good (Row (K), U - 1, K));
         Diagonal := Row (Y);
         Left := (U - X, Y);
         Row (Y) := Left;
         for V in Y + 1 .. J loop
            pragma
              Loop_Invariant
                (Good (Diagonal, U - 1, V - 1) and then Good (Left, U, V - 1));
            pragma
              Loop_Invariant (for all K in Y .. V - 1 => Good (Row (K), U, K));
            pragma
              Loop_Invariant (for all K in V .. J => Good (Row (K), U - 1, K));
            Above := Row (V);
            Paired :=
              Diagonal.Distance
              + Diagonal_Cost
                  (A (A'First + (U - 1)),
                   B (B'First + (V - 1)),
                   Insert_Delete);
            if Paired <= Above.Distance + 1
              and then Paired <= Left.Distance + 1
            then
               Next := (Paired, Diagonal.Cut);
               if U > Middle then
                  pragma
                    Assert
                      (Cost (A, B, Middle, Next.Cut, U, V)
                         <= Cost (A, B, Middle, Next.Cut, U - 1, V - 1)
                            + Diagonal_Cost
                                (A (A'First + (U - 1)),
                                 B (B'First + (V - 1)),
                                 Insert_Delete));
               end if;
            elsif Above.Distance <= Left.Distance then
               Next := (Above.Distance + 1, Above.Cut);
               if U > Middle then
                  pragma
                    Assert
                      (Cost (A, B, Middle, Next.Cut, U, V)
                         <= Cost (A, B, Middle, Next.Cut, U - 1, V) + 1);
               end if;
            else
               Next := (Left.Distance + 1, Left.Cut);
               if U > Middle then
                  pragma
                    Assert
                      (Cost (A, B, Middle, Next.Cut, U, V)
                         <= Cost (A, B, Middle, Next.Cut, U, V - 1) + 1);
               end if;
            end if;
            if U = Middle then
               Next.Cut := V;
            end if;
            pragma Assert (Good (Next, U, V));
            Row (V) := Next;
            Diagonal := Above;
            Left := Next;
         end loop;
      end loop;
      return Result : constant Count := Row (J).Cut do
         Free (Row);
      end return;
   end Split;

   procedure Join
     (A, B : Sequence; List : Matches; L : Natural; X, Y, U, V, I, J : Count)
   with
     Ghost,
     Pre  =>
       List'Last in List'First - 1 .. Max_Length
       and then L <= List'Length
       and then Common
                  (A, B, List (List'First .. List'First - 1 + L), X, Y, U, V)
       and then Common (A, B, List (List'First + L .. List'Last), U, V, I, J),
     Post => Common (A, B, List, X, Y, I, J)
   is
   begin
      for K in List'Range loop
         pragma
           Assert (List (K).X in X + 1 .. I and then List (K).Y in Y + 1 .. J);
         pragma
           Assert
             (if K > List'First
                then
                  List (K - 1).X < List (K).X
                  and then List (K - 1).Y < List (K).Y);
         pragma
           Assert
             (A (A'First + (List (K).X - 1)) = B (B'First + (List (K).Y - 1)));
         --  Keep the original array bounds while extending the joined prefix.
         pragma
           Loop_Invariant
             (for all T in List'First .. K =>
                List (T).X in X + 1 .. I and then List (T).Y in Y + 1 .. J);
         pragma
           Loop_Invariant
             (for all T in List'First + 1 .. K =>
                List (T - 1).X < List (T).X
                and then List (T - 1).Y < List (T).Y);
         pragma
           Loop_Invariant
             (for all T in List'First .. K =>
                A (A'First + (List (T).X - 1))
                = B (B'First + (List (T).Y - 1)));
      end loop;
   end Join;

   procedure Build
     (A, B       : Sequence;
      X, Y, I, J : Count;
      List       : out Matches;
      Used       : out Natural)
   with
     Pre                =>
       In_Range (A, B)
       and then I in X .. A'Length
       and then J in Y .. B'Length
       and then List'Last in List'First - 1 .. Max_Length
       and then List'Length >= Natural'Min (I - X, J - Y),
     Post               =>
       Used <= Natural'Min (I - X, J - Y)
       and then Common
                  (A,
                   B,
                   List (List'First .. List'First - 1 + Used),
                   X,
                   Y,
                   I,
                   J)
       and then 2 * Used >= (I - X) + (J - Y) - Cost (A, B, X, Y, I, J),
     Subprogram_Variant => (Decreases => I - X)
   is
   begin
      List := [others => (1, 1)];
      Used := 0;
      if X = I or else Y = J then
         return;
      elsif X + 1 = I then
         for V in Y + 1 .. J loop
            pragma
              Loop_Invariant (Cost (A, B, X, Y, I, V - 1) = 1 + (V - 1 - Y));
            if A (A'First + X) = B (B'First + (V - 1)) then
               List (List'First) := (I, V);
               Used := 1;
               return;
            end if;
            pragma Assert (Cost (A, B, X, Y, I, V) = 1 + (V - Y));
         end loop;
      else
         declare
            Middle : constant Count := X + (I - X) / 2;
            Cut    : constant Count := Split (A, B, X, Y, I, J, Middle);
            L, R   : Natural;
         begin
            Build
              (A,
               B,
               X,
               Y,
               Middle,
               Cut,
               List
                 (List'First
                  .. List'First - 1 + Natural'Min (Middle - X, Cut - Y)),
               L);
            Build
              (A,
               B,
               Middle,
               Cut,
               I,
               J,
               List
                 (List'First
                  + L
                  .. List'First - 1 + L + Natural'Min (I - Middle, J - Cut)),
               R);
            pragma
              Assert
                (Common
                   (A,
                    B,
                    List (List'First .. List'First - 1 + L),
                    X,
                    Y,
                    Middle,
                    Cut));
            pragma
              Assert
                (Common
                   (A,
                    B,
                    List (List'First + L .. List'First - 1 + L + R),
                    Middle,
                    Cut,
                    I,
                    J));
            Used := L + R;
            Join
              (A,
               B,
               List (List'First .. List'First - 1 + Used),
               L,
               X,
               Y,
               Middle,
               Cut,
               I,
               J);
         end;
      end if;
   end Build;

   procedure Hirschberg
     (A, B : Sequence; List : out Matches; Last : out Natural) is
   begin
      Build (A, B, 0, 0, A'Length, B'Length, List, Last);
      Lemma_Length_Bound (A, B, List (1 .. Last), 0, 0, A'Length, B'Length);
   end Hirschberg;
end Sequence_Diffs.Distances.Subsequences;
