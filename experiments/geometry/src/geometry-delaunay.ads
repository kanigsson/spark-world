package Geometry.Delaunay
  with SPARK_Mode
is
   type Triangle is record
      A, B, C : Positive;
   end record;

   function Earlier (A, B : Point) return Boolean
   is (A.X < B.X or else (A.X = B.X and then A.Y < B.Y));
   function Representative (P : Point_Array; I : Positive) return Boolean
   is (for all J in P'First .. I - 1 => P (J) /= P (I))
   with Pre => I in P'Range;

   --  A is the lexicographically smallest site of an empty circle.
   --  Collinear boundary sites of the lifted face give a fan rooted at A.
   function Allows (A, B, C, Q : Point) return Boolean
   is (case In_Circle (B, C, A, Q) is
         when Negative      => True,
         when Positive_Sign => False,
         when Zero          =>
           not Earlier (Q, A) and then Orientation (B, C, Q) /= Negative);

   function Is_Face (P : Point_Array; F : Triangle) return Boolean
   is (F.A in P'Range
       and then F.B in P'Range
       and then F.C in P'Range
       and then Representative (P, F.A)
       and then Representative (P, F.B)
       and then Representative (P, F.C)
       and then Earlier (P (F.A), P (F.B))
       and then Earlier (P (F.A), P (F.C))
       and then Orientation (P (F.B), P (F.C), P (F.A)) = Positive_Sign
       and then (for all Q of P => Allows (P (F.A), P (F.B), P (F.C), Q)));

   --  A nonzero answer is the original index of the unique triangle
   --  opposite the directed edge B,C in the canonical representation.
   function Opposite (P : Point_Array; B, C : Positive) return Natural
   with
     Pre  => B in P'Range and then C in P'Range,
     Post =>
       (if Opposite'Result /= 0 then Is_Face (P, (Opposite'Result, B, C)))
       and then (for all A in P'Range =>
                   (if Is_Face (P, (A, B, C)) then A = Opposite'Result));
   function Reference_Opposite
     (P : Point_Array; B, C : Positive) return Natural
   with
     Pre  => B in P'Range and then C in P'Range,
     Post =>
       (if Reference_Opposite'Result /= 0
        then Is_Face (P, (Reference_Opposite'Result, B, C)))
       and then (for all A in P'Range =>
                   (if Is_Face (P, (A, B, C))
                    then A = Reference_Opposite'Result));

   type Edge_Number is range 0 .. (2**31 - 1)**2;
   function Edge_Count (P : Point_Array) return Edge_Number
   is (Edge_Number (P'Length) * Edge_Number (P'Length));
   function Row (P : Point_Array; E : Edge_Number) return Positive
   is (P'First + Natural ((E - 1) / Edge_Number (P'Length)))
   with Pre => E in 1 .. Edge_Count (P), Post => Row'Result in P'Range;
   function Column (P : Point_Array; E : Edge_Number) return Positive
   is (P'First + Natural ((E - 1) mod Edge_Number (P'Length)))
   with Pre => E in 1 .. Edge_Count (P), Post => Column'Result in P'Range;
   function Number (P : Point_Array; B, C : Positive) return Edge_Number
   is (1
       + Edge_Number (B - P'First) * Edge_Number (P'Length)
       + Edge_Number (C - P'First))
   with
     Pre  => B in P'Range and then C in P'Range,
     Post =>
       Number'Result in 1 .. Edge_Count (P)
       and then Row (P, Number'Result) = B
       and then Column (P, Number'Result) = C;

   function Empty_Edge (P : Point_Array; B, C : Positive) return Boolean
   is (for all A in P'Range => not Is_Face (P, (A, B, C)))
   with
     Ghost,
     Pre      => B in P'Range and then C in P'Range,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");
   function Skipped
     (P : Point_Array; After, Through : Edge_Number) return Boolean
   is (for all E in After .. Through =>
         (if E > After then Empty_Edge (P, Row (P, E), Column (P, E))))
   with Ghost, Pre => Through <= Edge_Count (P);

   type Cursor (Found : Boolean := False) is record
      case Found is
         when True =>
            Face : Triangle;
            Edge : Edge_Number;

         when False =>
            null;
      end case;
   end record;

   --  Start with After = 0. Resume at the returned Edge. Exhaustion proves
   --  that there are no remaining triangles, including on degenerate inputs.
   function Next (P : Point_Array; After : Edge_Number := 0) return Cursor
   with
     Pre  => After <= Edge_Count (P),
     Post =>
       (if Next'Result.Found
        then
          Is_Face (P, Next'Result.Face)
          and then Next'Result.Edge
                   = Number (P, Next'Result.Face.B, Next'Result.Face.C)
          and then After < Next'Result.Edge)
       and then Skipped
                  (P,
                   After,
                   (if Next'Result.Found
                    then Next'Result.Edge - 1
                    else Edge_Count (P)));
end Geometry.Delaunay;
