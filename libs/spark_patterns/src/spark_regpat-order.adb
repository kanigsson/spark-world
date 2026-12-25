package body Spark_Regpat.Order
  with SPARK_Mode
is
   package Convert is new Numbers.Signed_Conversions (Long_Long_Integer);
   Radix : constant Big_Positive := 34_359_738_368;

   --  Exponential spacing makes an arbitrary shorter interval cheaper.
   --  The coefficients reserve four units for the body of a group and
   --  five for each remaining iteration, including the final exit.
   function Power (N : Address) return Big_Positive
   is (if N = 0 then 1 else Radix * Power (N - 1))
   with Subprogram_Variant => (Decreases => N);

   procedure Increase (A, B : Address)
   with Pre => A < B, Post => Radix * Power (A) <= Power (B)
   is
   begin
      for J in A + 1 .. B loop
         pragma Loop_Invariant (Radix * Power (A) <= Power (J));
      end loop;
   end Increase;

   function Weight (T : Point) return Big_Positive
   is (Convert.To_Big_Integer (Factor (T)) * Power (Size (T)));

   procedure Smaller (L, R : Point)
   with
     Pre  => not Below (L => R, R => L),
     Post =>
       Weight (L) <= Weight (R)
       and (if Below (L, R) then Weight (L) < Weight (R))
   is
   begin
      if Size (L) < Size (R) then
         Increase (Size (L), Size (R));
         pragma Assert (Weight (L) < Radix * Power (Size (L)));
         pragma Assert (Power (Size (R)) <= Weight (R));
      end if;
   end Smaller;

   function Sum (F : Frame_Array; N : Address) return Big_Natural
   is (if N = 0 then 0 else Sum (F, N - 1) + Weight (F (N)))
   with
     Pre                => F'First = 1 and then N <= F'Last,
     Subprogram_Variant => (Decreases => N);

   procedure Prefix (F, G : Frame_Array; N : Address)
   with
     Pre  =>
       F'First = 1
       and then G'First = 1
       and then N <= F'Last
       and then N <= G'Last
       and then (for all I in 1 .. N => F (I) = G (I)),
     Post => Sum (F, N) = Sum (G, N)
   is
   begin
      for I in 0 .. N loop
         pragma Loop_Invariant (Sum (F, I) = Sum (G, I));
      end loop;
   end Prefix;

   function Rank (S : State) return Big_Natural
   is (Weight (S.Here) + Sum (S.Frames, Natural'Min (S.Top, S.Depth)));

   procedure Pushed (T, Dest : Point)
   with
     Pre  =>
       T.High > 0
       and T.Kind = Group
       and Dest.Kind = Branch
       and Size (Dest) <= Size (T),
     Post => Weight (Dest) + Weight (Suspended (T)) < Weight (T)
   is
   begin
      if Size (Dest) < Size (T) then
         Increase (Size (Dest), Size (T));
      end if;
      pragma Assert (Weight (Dest) <= 4 * Power (Size (T)));
      pragma
        Assert (Weight (Suspended (T)) = Weight (T) - 5 * Power (Size (T)));
   end Pushed;

   function Child (S : State; J : Jump) return State is
      R : constant State := Updated (S, J);
   begin
      case J.Edit is
         when Stay =>
            Smaller (J.Dest, S.Here);
            Prefix (S.Frames, R.Frames, S.Top);

         when Push =>
            Prefix (S.Frames, R.Frames, S.Top);
            Pushed (S.Here, J.Dest);
            pragma
              Assert
                (Sum (R.Frames, R.Top)
                   = Sum (S.Frames, S.Top) + Weight (Suspended (S.Here)));

         when Pop  =>
            Prefix (S.Frames, R.Frames, S.Top - 1);
            Smaller (J.Dest, Head (S));
            pragma
              Assert
                (Sum (S.Frames, S.Top)
                   = Sum (R.Frames, R.Top) + Weight (Head (S)));
      end case;
      return R;
   end Child;

   --  At a fork both subtrees have strictly smaller rank. Reserve one
   --  unit for inspecting this node and enough for both subtrees.
   function Work (N : Big_Natural) return Big_Positive
   is (if N = 0 then 1 else 1 + 2 * Work (N - 1));

   procedure Grows (A, B : Big_Natural)
   with Pre => A < B, Post => 2 * Work (A) < Work (B)
   is
      J : Big_Natural := A + 1;
   begin
      while J < B loop
         pragma Loop_Variant (Decreases => B - J);
         pragma Loop_Invariant (J <= B and 2 * Work (A) < Work (J));
         J := J + 1;
      end loop;
   end Grows;

   procedure Split (Parent, Left, Right : Big_Natural) is
   begin
      Grows (Left, Parent);
      Grows (Right, Parent);
   end Split;
end Spark_Regpat.Order;
