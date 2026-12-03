with Interfaces;

package body Geometry.Pairs
  with SPARK_Mode
is
   use Model;
   procedure Weaken (P : Point_Array; Last : Natural; Earlier, Now : Distance)
   with
     Ghost,
     Pre  =>
       Last <= P'Last
       and then Now <= Earlier
       and then Prefix_Bound (P, Last, Earlier),
     Post => Prefix_Bound (P, Last, Now)
   is
   begin
      for U in P'First .. Last loop
         pragma Assert (Row_Bound (P, U, P'Last, Earlier));
         pragma Assert (Row_Bound (P, U, P'Last, Now));
         pragma Loop_Invariant (Prefix_Bound (P, U, Now));
      end loop;
   end Weaken;

   procedure Scan (P : Point_Array; I : Positive; Best : in out Index_Pair)
   with
     Pre  => I in P'Range and then Valid (P, Best),
     Post =>
       Valid (P, Best)
       and then Separation (P, Best) <= Separation (P, Best'Old)
       and then Row_Bound (P, I, P'Last, Separation (P, Best))
   is
   begin
      for J in P'Range loop
         if I /= J and then Distance_At (P, I, J) < Separation (P, Best) then
            Best := (I, J);
         end if;
         pragma Loop_Invariant (Valid (P, Best));
         pragma
           Loop_Invariant
             (Separation (P, Best) <= Separation (P, Best'Loop_Entry));
         pragma Loop_Invariant (Row_Bound (P, I, J, Separation (P, Best)));
      end loop;
   end Scan;

   function Reference (P : Point_Array) return Index_Pair is
      Best : Index_Pair := (P'First, P'First + 1);
   begin
      for I in P'Range loop
         declare
            Old_D : constant Distance := Separation (P, Best)
            with Ghost;
         begin
            Scan (P, I, Best);
            Weaken (P, I - 1, Old_D, Separation (P, Best));
         end;
         pragma Loop_Invariant (Valid (P, Best));
         pragma Loop_Invariant (Prefix_Bound (P, I, Separation (P, Best)));
      end loop;
      return Best;
   end Reference;
   function Contains (B : Box; P : Point) return Boolean
   is (P.X in B.Left .. B.Right and then P.Y in B.Bottom .. B.Top);

   function Union (A, B : Box) return Box
   is (Coordinate'Min (A.Left, B.Left),
       Coordinate'Max (A.Right, B.Right),
       Coordinate'Min (A.Bottom, B.Bottom),
       Coordinate'Max (A.Top, B.Top));

   function Gap (X, Lo, Hi : Coordinate) return Displacement
   is (if X < Lo
       then Wide (Lo) - Wide (X)
       elsif X > Hi
       then Wide (X) - Wide (Hi)
       else 0);

   function Lower_Bound (Q : Point; B : Box) return Distance
   is (Gap (Q.X, B.Left, B.Right)**2 + Gap (Q.Y, B.Bottom, B.Top)**2);
   procedure Bound_Point (Q, P : Point; B : Box)
   with
     Ghost,
     Pre  => Contains (B, P),
     Post => Lower_Bound (Q, B) <= Squared_Distance (Q, P)
   is
      procedure Axis (X, Y, Lo, Hi : Coordinate)
      with
        Pre  => Y in Lo .. Hi,
        Post => Gap (X, Lo, Hi)**2 <= (Wide (X) - Wide (Y))**2
      is
      begin
         pragma Assert (Gap (X, Lo, Hi) <= abs (Wide (X) - Wide (Y)));
      end Axis;
   begin
      Axis (Q.X, P.X, B.Left, B.Right);
      Axis (Q.Y, P.Y, B.Bottom, B.Top);
      pragma Assert (Gap (Q.X, B.Left, B.Right)**2 <= DX (Q, P)**2);
      pragma Assert (Gap (Q.Y, B.Bottom, B.Top)**2 <= DY (Q, P)**2);
      pragma Assert (Squared_Distance (Q, P) = DX (Q, P)**2 + DY (Q, P)**2);
   end Bound_Point;

   function Middle (Lo, Hi : Positive) return Positive
   is (Lo + (Hi - Lo) / 2)
   with Pre => Lo <= Hi, Post => Middle'Result in Lo .. Hi;

   function Tree_Valid
     (P : Point_Array; O : Indices; T : Box_Array) return Boolean
   with
     Ghost,
     Pre                =>
       O'Length > 0
       and then T'First = O'First
       and then T'Last = O'Last
       and then (for all Id of O => Id in P'Range),
     Subprogram_Variant => (Decreases => O'Length),
     Post               =>
       Tree_Valid'Result
       = (declare
            M : constant Positive := Middle (O'First, O'Last);
          begin
            (for all Id of O => Contains (T (M), P (Id)))
            and then (if M > O'First
                      then
                        Tree_Valid
                          (P, O (O'First .. M - 1), T (O'First .. M - 1)))
            and then (if M < O'Last
                      then
                        Tree_Valid
                          (P, O (M + 1 .. O'Last), T (M + 1 .. O'Last))));
   function Tree_Valid
     (P : Point_Array; O : Indices; T : Box_Array) return Boolean
   is (declare
         M : constant Positive := Middle (O'First, O'Last);
       begin
         (for all Id of O => Contains (T (M), P (Id)))
         and then (if M > O'First
                   then
                     Tree_Valid
                       (P, O (O'First .. M - 1), T (O'First .. M - 1)))
         and then (if M < O'Last
                   then
                     Tree_Valid
                       (P, O (M + 1 .. O'Last), T (M + 1 .. O'Last))));

   procedure Join_Tree (P : Point_Array; O : Indices; T : Box_Array)
   with
     Ghost,
     Pre  =>
       O'Length > 0
       and then T'First = O'First
       and then T'Last = O'Last
       and then (for all Id of O => Id in P'Range)
       and then (declare
                   M : constant Positive := Middle (O'First, O'Last);
                 begin
                   (for all Id of O => Contains (T (M), P (Id)))
                   and then (if M > O'First
                             then
                               Tree_Valid
                                 (P,
                                  O (O'First .. M - 1),
                                  T (O'First .. M - 1)))
                   and then (if M < O'Last
                             then
                               Tree_Valid
                                 (P,
                                  O (M + 1 .. O'Last),
                                  T (M + 1 .. O'Last)))),
     Post => Tree_Valid (P, O, T)
   is
   begin
      null;
   end Join_Tree;

   procedure Build (P : Point_Array; O : Indices; T : in out Box_Array)
   with
     Pre                =>
       O'Length > 0
       and then T'First = O'First
       and then T'Last = O'Last
       and then (for all Id of O => Id in P'Range),
     Post               => Tree_Valid (P, O, T),
     Subprogram_Variant => (Decreases => O'Length)
   is
      M : constant Positive := Middle (O'First, O'Last);
      V : constant Point := P (O (M));
      B : Box := (V.X, V.X, V.Y, V.Y);
   begin
      if M > O'First then
         Build (P, O (O'First .. M - 1), T (O'First .. M - 1));
         B := Union (B, T (Middle (O'First, M - 1)));
      end if;
      pragma Assert (for all J in O'First .. M => Contains (B, P (O (J))));
      if M < O'Last then
         Build (P, O (M + 1 .. O'Last), T (M + 1 .. O'Last));
         B := Union (B, T (Middle (M + 1, O'Last)));
      end if;
      pragma Assert (for all J in O'Range => Contains (B, P (O (J))));
      T (M) := B;
      pragma
        Assert
          (if M > O'First
             then Tree_Valid (P, O (O'First .. M - 1), T (O'First .. M - 1)));
      pragma
        Assert
          (if M < O'Last
             then Tree_Valid (P, O (M + 1 .. O'Last), T (M + 1 .. O'Last)));
      pragma Assert (for all Id of O => Contains (T (M), P (Id)));
      Join_Tree (P, O, T);
   end Build;

   procedure Bound_Subtree
     (P : Point_Array; Q : Positive; O : Indices; B : Box)
   with
     Ghost,
     Pre  =>
       Q in P'Range
       and then (for all Id of O =>
                   Id in P'Range and then Contains (B, P (Id))),
     Post =>
       (for all Id of O => Lower_Bound (P (Q), B) <= Distance_At (P, Q, Id))
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Distance_At);
   begin
      for J in O'Range loop
         Bound_Point (P (Q), P (O (J)), B);
         pragma
           Loop_Invariant
             (for all K in O'First .. J =>
                Lower_Bound (P (Q), B) <= Distance_At (P, Q, O (K)));
      end loop;
   end Bound_Subtree;

   procedure Search
     (P    : Point_Array;
      Q    : Positive;
      O    : Indices;
      T    : Box_Array;
      Best : in out Index_Pair)
   with
     Pre                =>
       Q in P'Range
       and then Valid (P, Best)
       and then O'Length > 0
       and then O'First = T'First
       and then O'Last = T'Last
       and then (for all Id of O => Id in P'Range)
       and then Tree_Valid (P, O, T),
     Post               =>
       Valid (P, Best)
       and then Separation (P, Best) <= Separation (P, Best'Old)
       and then (for all Id of O =>
                   (if Id /= Q
                    then Separation (P, Best) <= Distance_At (P, Q, Id))),
     Subprogram_Variant => (Decreases => O'Length)
   is
      M : constant Positive := Middle (O'First, O'Last);
   begin
      if Lower_Bound (P (Q), T (M)) >= Separation (P, Best) then
         Bound_Subtree (P, Q, O, T (M));
         return;
      end if;
      if O (M) /= Q and then Distance_At (P, Q, O (M)) < Separation (P, Best)
      then
         Best := (Q, O (M));
      end if;
      if M > O'First then
         Search (P, Q, O (O'First .. M - 1), T (O'First .. M - 1), Best);
      end if;
      if M < O'Last then
         Search (P, Q, O (M + 1 .. O'Last), T (M + 1 .. O'Last), Best);
      end if;
   end Search;

   --  Interleave the coordinate bits to put nearby points near one another
   --  in the tree. The bounding boxes certify every pruning decision.
   function Morton (P : Point) return Sort_Key is
      use Interfaces;
      function Spread (V : Coordinate) return Unsigned_64 is
         X : Unsigned_64 := Unsigned_64 (Wide (V) + 2**31);
      begin
         X := (X or Shift_Left (X, 16)) and 16#0000_FFFF_0000_FFFF#;
         X := (X or Shift_Left (X, 8)) and 16#00FF_00FF_00FF_00FF#;
         X := (X or Shift_Left (X, 4)) and 16#0F0F_0F0F_0F0F_0F0F#;
         X := (X or Shift_Left (X, 2)) and 16#3333_3333_3333_3333#;
         return (X or Shift_Left (X, 1)) and 16#5555_5555_5555_5555#;
      end Spread;
   begin
      return Wide (Spread (P.X) or Shift_Left (Spread (P.Y), 1));
   end Morton;

   procedure Unsort_Bound
     (P : Point_Array; I : Positive; O, R : Indices; D : Distance)
   with
     Ghost,
     Pre  =>
       I in P'Range
       and then O'First = P'First
       and then O'Last = P'Last
       and then Permutation (O, R)
       and then (for all Id of O =>
                   (if Id /= I then D <= Distance_At (P, I, Id))),
     Post => Row_Bound (P, I, P'Last, D)
   is
   begin
      for J in P'Range loop
         pragma Assert (O (R (J)) = J);
         pragma Assert (if J /= I then D <= Distance_At (P, I, O (R (J))));
         pragma Loop_Invariant (Row_Bound (P, I, J, D));
      end loop;
   end Unsort_Bound;

   procedure Prepare (P : Point_Array; O, R : out Indices; T : out Box_Array)
   with Refined_Post => Permutation (O, R) and then Tree_Valid (P, O, T)
   is
      K : constant Keys (P'Range) := [for I in P'Range => Morton (P (I))];
   begin
      Sort (K, O, R);
      T := [others => (others => 0)];
      Build (P, O, T);
   end Prepare;

   function Closest (P : Point_Array) return Index_Pair is
      O, R : Indices (P'Range);
      T    : Box_Array (P'Range);
      Best : Index_Pair := (P'First, P'First + 1);
   begin
      Prepare (P, O, R, T);
      for I in P'Range loop
         declare
            Old_D : constant Distance := Separation (P, Best)
            with Ghost;
         begin
            Search (P, I, O, T, Best);
            Unsort_Bound (P, I, O, R, Separation (P, Best));
            Weaken (P, I - 1, Old_D, Separation (P, Best));
         end;
         pragma Loop_Invariant (Valid (P, Best));
         pragma Loop_Invariant (Prefix_Bound (P, I, Separation (P, Best)));
         if Separation (P, Best) = 0 then
            pragma Assert (Prefix_Bound (P, P'Last, 0));
            pragma Assert (Is_Closest (P, Best));
            return Best;
         end if;
      end loop;
      pragma Assert (Prefix_Bound (P, P'Last, Separation (P, Best)));
      return Best;
   end Closest;
end Geometry.Pairs;
