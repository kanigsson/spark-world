package body Geometry.Delaunay
  with SPARK_Mode
is
   function Lift (B, C, P : Point) return Minor
   is (DX (P, B) * DX (P, C) + DY (P, B) * DY (P, C));

   procedure Translate (P, Q, O : Point)
   with
     Ghost,
     Post =>
       Value (DX (P, Q)) = Value (DX (P, O)) - Value (DX (Q, O))
       and Value (DY (P, Q)) = Value (DY (P, O)) - Value (DY (Q, O))
   is
   begin
      null;
   end Translate;

   procedure Polynomial (BX, BY, CX, CY, UX, UY : Big.Valid_Big_Integer)
   with
     Ghost,
     Post =>
       (BX * BX + BY * BY)
       * (CX * UY - CY * UX)
       + (CX * CX + CY * CY) * (UX * BY - UY * BX)
       + (UX * UX + UY * UY) * (BX * CY - BY * CX)
       = ((UX - BX) * (UX - CX) + (UY - BY) * (UY - CY))
         * (BX * CY - BY * CX)
         - (BX * CX + BY * CY)
           * ((CX - BX) * (UY - BY) - (CY - BY) * (UX - BX))
   is
   begin
      null;
   end Polynomial;

   procedure Relative_Area (B, C, U, V : Point)
   with
     Ghost,
     Post =>
       Value (Twice_Area (B, C, U))
       = (Value (DX (C, V)) - Value (DX (B, V)))
         * (Value (DY (U, V)) - Value (DY (B, V)))
         - (Value (DY (C, V)) - Value (DY (B, V)))
           * (Value (DX (U, V)) - Value (DX (B, V)))
   is
   begin
      Translate (C, B, V);
      Translate (U, B, V);
      pragma
        Assert
          (Value (Twice_Area (B, C, U))
             = Value (DX (C, B))
               * Value (DY (U, B))
               - Value (DY (C, B)) * Value (DX (U, B)));
   end Relative_Area;

   procedure Relative_Lift (B, C, U, V : Point)
   with
     Ghost,
     Post =>
       Value (Lift (B, C, U))
       = (Value (DX (U, V)) - Value (DX (B, V)))
         * (Value (DX (U, V)) - Value (DX (C, V)))
         + (Value (DY (U, V)) - Value (DY (B, V)))
           * (Value (DY (U, V)) - Value (DY (C, V)))
   is
   begin
      Translate (U, B, V);
      Translate (U, C, V);
      pragma
        Assert
          (Value (Lift (B, C, U))
             = Value (DX (U, B))
               * Value (DX (U, C))
               + Value (DY (U, B)) * Value (DY (U, C)));
   end Relative_Lift;

   procedure At_Origin (B, C, V : Point)
   with
     Ghost,
     Post =>
       Value (Twice_Area (B, C, V))
       = Value (DX (B, V))
         * Value (DY (C, V))
         - Value (DY (B, V)) * Value (DX (C, V))
       and Value (Lift (B, C, V))
           = Value (DX (B, V))
             * Value (DX (C, V))
             + Value (DY (B, V)) * Value (DY (C, V))
   is
   begin
      Relative_Area (B, C, V, V);
      Relative_Lift (B, C, V, V);
      pragma Assert (DX (V, V) = 0 and DY (V, V) = 0);
   end At_Origin;

   procedure Substitute
     (BX, BY, CX, CY, UX, UY, NB, NC, NU, CU, UB, BC, LU, LV, TU, TV, D :
        Big.Valid_Big_Integer)
   with
     Ghost,
     Pre  =>
       NB = BX * BX + BY * BY
       and then NC = CX * CX + CY * CY
       and then NU = UX * UX + UY * UY
       and then CU = CX * UY - CY * UX
       and then UB = UX * BY - UY * BX
       and then BC = BX * CY - BY * CX
       and then LU = (UX - BX) * (UX - CX) + (UY - BY) * (UY - CY)
       and then LV = BX * CX + BY * CY
       and then TU = (CX - BX) * (UY - BY) - (CY - BY) * (UX - BX)
       and then TV = BC
       and then D = NB * CU + NC * UB + NU * BC,
     Post => D = LU * TV - LV * TU
   is
   begin
      Polynomial (BX, BY, CX, CY, UX, UY);
   end Substitute;

   procedure Terms (O, P, Q : Point)
   with
     Ghost,
     Post =>
       Value (Twice_Area (O, P, Q))
       = Value (DX (P, O))
         * Value (DY (Q, O))
         - Value (DY (P, O)) * Value (DX (Q, O))
       and then Value (Squared_Distance (P, O))
                = Value (DX (P, O))
                  * Value (DX (P, O))
                  + Value (DY (P, O)) * Value (DY (P, O))
   is
   begin
      null;
   end Terms;

   procedure Expand (B, C, U, V : Point)
   with
     Ghost,
     Post =>
       Circle_Value (B, C, U, V)
       = Value (Lift (B, C, U))
         * Value (Twice_Area (B, C, V))
         - Value (Lift (B, C, V)) * Value (Twice_Area (B, C, U))
   is
   begin
      Relative_Area (B, C, U, V);
      Relative_Lift (B, C, U, V);
      At_Origin (B, C, V);
      Terms (V, C, U);
      Terms (V, U, B);
      Terms (V, B, C);
      Substitute
        (Value (DX (B, V)),
         Value (DY (B, V)),
         Value (DX (C, V)),
         Value (DY (C, V)),
         Value (DX (U, V)),
         Value (DY (U, V)),
         Value (Squared_Distance (B, V)),
         Value (Squared_Distance (C, V)),
         Value (Squared_Distance (U, V)),
         Value (Twice_Area (V, C, U)),
         Value (Twice_Area (V, U, B)),
         Value (Twice_Area (V, B, C)),
         Value (Lift (B, C, U)),
         Value (Lift (B, C, V)),
         Value (Twice_Area (B, C, U)),
         Value (Twice_Area (B, C, V)),
         Circle_Value (B, C, U, V));
   end Expand;

   procedure Exchange (B, C, A, D : Point)
   with Ghost, Post => Circle_Value (B, C, A, D) = -Circle_Value (B, C, D, A)
   is
   begin
      Expand (B, C, A, D);
      Expand (B, C, D, A);
   end Exchange;

   --  If both sites are on the left, the other site, a cocircular tie, or
   --  the earlier occurrence of a duplicate rules out at least one face.
   function Prefer (P : Point_Array; B, C, A, D : Positive) return Boolean
   is (case In_Circle (P (B), P (C), P (A), P (D)) is
         when Positive_Sign => True,
         when Negative      => False,
         when Zero          =>
           Earlier (P (D), P (A)) or else (P (D) = P (A) and then D < A))
   with
     Pre =>
       B in P'Range
       and then C in P'Range
       and then A in P'Range
       and then D in P'Range;

   procedure Eliminate (P : Point_Array; B, C, A, D : Positive)
   with
     Ghost,
     Pre  =>
       A in P'Range
       and then B in P'Range
       and then C in P'Range
       and then D in P'Range
       and then A /= D,
     Post =>
       (if Prefer (P, B, C, A, D)
        then not Is_Face (P, (A, B, C))
        else not Is_Face (P, (D, B, C)))
   is
   begin
      Exchange (P (B), P (C), P (A), P (D));
      if P (A) /= P (D) then
         if Prefer (P, B, C, A, D) then
            pragma Assert (not Allows (P (A), P (B), P (C), P (D)));
         else
            pragma Assert (not Allows (P (D), P (B), P (C), P (A)));
         end if;
      else
         pragma
           Assert
             (if A < D
                then not Representative (P, D)
                else not Representative (P, A));
      end if;
   end Eliminate;

   --  A point strictly inside the disk with diameter BC stays inside any
   --  circle through BC whose center moves towards that point's half-plane.
   --  Two such witnesses on opposite sides therefore rule out the edge.
   procedure Inside (B, C, A, W : Point)
   with
     Ghost,
     Pre  =>
       Twice_Area (B, C, A) > 0
       and then Lift (B, C, W) < 0
       and then (if Lift (B, C, A) >= 0
                 then Twice_Area (B, C, W) >= 0
                 else Twice_Area (B, C, W) <= 0),
     Post => not Allows (A, B, C, W)
   is
      procedure Positive_Difference (X, Y, M, N : Wide)
      with
        Pre  =>
          M < 0 and then N > 0 and then (if X >= 0 then Y >= 0 else Y <= 0),
        Post => Value (X) * Value (Y) - Value (M) * Value (N) > 0
      is
      begin
         null;
      end Positive_Difference;
   begin
      Expand (B, C, A, W);
      Positive_Difference
        (Lift (B, C, A),
         Twice_Area (B, C, W),
         Lift (B, C, W),
         Twice_Area (B, C, A));
   end Inside;

   procedure Exclude (P : Point_Array; B, C, L, R : Positive)
   with
     Ghost,
     Pre  =>
       B in P'Range
       and then C in P'Range
       and then L in P'Range
       and then R in P'Range
       and then Lift (P (B), P (C), P (L)) < 0
       and then Lift (P (B), P (C), P (R)) < 0
       and then Twice_Area (P (B), P (C), P (L)) >= 0
       and then Twice_Area (P (B), P (C), P (R)) <= 0,
     Post => (for all A in P'Range => not Is_Face (P, (A, B, C)))
   is
   begin
      for A in P'Range loop
         if Twice_Area (P (B), P (C), P (A)) > 0 then
            declare
               W : constant Positive :=
                 (if Lift (P (B), P (C), P (A)) >= 0 then L else R);
            begin
               Inside (P (B), P (C), P (A), P (W));
            end;
         end if;
         pragma
           Loop_Invariant
             (for all J in P'First .. A => not Is_Face (P, (J, B, C)));
      end loop;
   end Exclude;

   function Blocked (P : Point_Array; B, C : Positive) return Boolean
   with
     Pre  => B in P'Range and then C in P'Range,
     Post =>
       (if Blocked'Result
        then (for all A in P'Range => not Is_Face (P, (A, B, C))))
   is
      L, R : Natural := 0;
   begin
      for I in P'Range loop
         pragma
           Loop_Invariant
             (L = 0
                or else (L in P'Range
                         and then Lift (P (B), P (C), P (L)) < 0
                         and then Twice_Area (P (B), P (C), P (L)) >= 0));
         pragma
           Loop_Invariant
             (R = 0
                or else (R in P'Range
                         and then Lift (P (B), P (C), P (R)) < 0
                         and then Twice_Area (P (B), P (C), P (R)) <= 0));
         if Lift (P (B), P (C), P (I)) < 0 then
            declare
               Side : constant Minor := Twice_Area (P (B), P (C), P (I));
            begin
               if Side >= 0 then
                  L := I;
               end if;
               if Side <= 0 then
                  R := I;
               end if;
               if L /= 0 and then R /= 0 then
                  Exclude (P, B, C, L, R);
                  return True;
               end if;
            end;
         end if;
      end loop;
      return False;
   end Blocked;

   function Opposite (P : Point_Array; B, C : Positive) return Natural is
      Best : Natural := 0;
   begin
      if P (B) = P (C) or else Blocked (P, B, C) then
         pragma Assert (for all J in P'Range => not Is_Face (P, (J, B, C)));
         return 0;
      end if;
      for I in P'Range loop
         pragma Loop_Invariant (Best = 0 or else Best in P'First .. I - 1);
         pragma
           Loop_Invariant
             (for all J in P'First .. I - 1 =>
                (if J /= Best then not Is_Face (P, (J, B, C))));
         if Earlier (P (I), P (B))
           and then Earlier (P (I), P (C))
           and then Orientation (P (B), P (C), P (I)) = Positive_Sign
         then
            if Best = 0 then
               Best := I;
            else
               Eliminate (P, B, C, Best, I);
               if Prefer (P, B, C, Best, I) then
                  Best := I;
               end if;
            end if;
         end if;
      end loop;
      pragma
        Assert
          (for all J in P'Range =>
             (if J /= Best then not Is_Face (P, (J, B, C))));
      if Best /= 0 and then Is_Face (P, (Best, B, C)) then
         return Best;
      else
         return 0;
      end if;
   end Opposite;

   function Reference_Opposite
     (P : Point_Array; B, C : Positive) return Natural
   is
      Answer : Natural := 0;
   begin
      for I in P'Range loop
         if Is_Face (P, (I, B, C)) then
            if Answer /= 0 then
               Eliminate (P, B, C, Answer, I);
               pragma Assert (False);
            end if;
            Answer := I;
         end if;
         pragma
           Loop_Invariant
             (Answer = 0
                or else (Answer in P'First .. I
                         and then Is_Face (P, (Answer, B, C))));
         pragma
           Loop_Invariant
             (for all J in P'First .. I =>
                (if Is_Face (P, (J, B, C)) then J = Answer));
      end loop;
      return Answer;
   end Reference_Opposite;

   procedure Vacant (P : Point_Array; B, C : Positive)
   with
     Ghost,
     Pre  =>
       B in P'Range
       and then C in P'Range
       and then (for all A in P'Range => not Is_Face (P, (A, B, C))),
     Post => Empty_Edge (P, B, C)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Empty_Edge);
   begin
      null;
   end Vacant;

   function Next (P : Point_Array; After : Edge_Number := 0) return Cursor is
      E    : Edge_Number := After;
      B, C : Positive;
   begin
      while E < Edge_Count (P) loop
         pragma Loop_Invariant (E in After .. Edge_Count (P));
         pragma Loop_Invariant (Skipped (P, After, E));
         pragma Loop_Variant (Increases => E);
         E := E + 1;
         B := Row (P, E);
         C := Column (P, E);
         pragma Assert (Number (P, B, C) = E);
         declare
            A : constant Natural := Opposite (P, B, C);
         begin
            if A /= 0 then
               return (True, (A, B, C), E);
            end if;
            Vacant (P, B, C);
         end;
      end loop;
      return (Found => False);
   end Next;
end Geometry.Delaunay;
