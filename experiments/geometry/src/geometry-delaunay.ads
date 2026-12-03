package Geometry.Delaunay
  with SPARK_Mode
is
   type Triangle is record
      A, B, C : Positive;
   end record;

   function Representative (P : Point_Array; I : Positive) return Boolean
   is (for all J in P'First .. I - 1 => P (J) /= P (I))
   with Pre => I in P'Range;

   --  A is the lexicographically smallest site of an empty circle.
   --  Cocircular sites form a convex polygon triangulated by a fan from A.
   function Allows (A, B, C, Q : Point) return Boolean
   is (case In_Circle (B, C, A, Q) is
         when Negative      => True,
         when Positive_Sign => False,
         when Zero          =>
           not Before (Q, A) and then Orientation (B, C, Q) /= Negative);

   function Is_Face (P : Point_Array; F : Triangle) return Boolean
   is (F.A in P'Range
       and then F.B in P'Range
       and then F.C in P'Range
       and then Representative (P, F.A)
       and then Representative (P, F.B)
       and then Representative (P, F.C)
       and then Before (P (F.A), P (F.B))
       and then Before (P (F.A), P (F.C))
       and then Orientation (P (F.B), P (F.C), P (F.A)) = Positive_Sign
       and then (for all Q of P => Allows (P (F.A), P (F.B), P (F.C), Q)))
   with
     Post =>
       (if Is_Face'Result
        then F.A in P'Range and then F.B in P'Range and then F.C in P'Range);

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

   function Is_Next
     (P : Point_Array; After : Edge_Number; Item : Cursor) return Boolean
   is ((if Item.Found
        then
          Is_Face (P, Item.Face)
          and then Item.Edge = Number (P, Item.Face.B, Item.Face.C)
          and then After < Item.Edge)
       and then Skipped
                  (P,
                   After,
                   (if Item.Found then Item.Edge - 1 else Edge_Count (P))))
   with Ghost, Pre => After <= Edge_Count (P);

   --  Start with After = 0. Resume at the returned Edge. Exhaustion proves
   --  that there are no remaining triangles, including on degenerate inputs.
   function Next (P : Point_Array; After : Edge_Number := 0) return Cursor
   with
     Pre  => After <= Edge_Count (P),
     Post => Is_Next (P, After, Next'Result);

   type Triangle_Array is array (Edge_Number range <>) of Triangle;

   package Model
     with Ghost
   is
      function Follows
        (P : Point_Array; After : Edge_Number; F : Triangle) return Boolean
      is (Is_Face (P, F)
          and then After < Number (P, F.B, F.C)
          and then Skipped (P, After, Number (P, F.B, F.C) - 1))
      with Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");
      function Prefix
        (P : Point_Array; After : Edge_Number; M : Triangle_Array)
         return Boolean
      is ((for all F of M => Is_Face (P, F))
          and then (for all I in M'Range =>
                      Follows
                        (P,
                         (if I = M'First
                          then After
                          else Number (P, M (I - 1).B, M (I - 1).C)),
                         M (I))));
      function End_Edge
        (P : Point_Array; After : Edge_Number; M : Triangle_Array)
         return Edge_Number
      is (if M'Length = 0
          then After
          else Number (P, M (M'Last).B, M (M'Last).C))
      with Pre => M'Length = 0 or else Is_Face (P, M (M'Last));
      function Complete
        (P : Point_Array; After : Edge_Number; M : Triangle_Array)
         return Boolean
      is (After <= Edge_Count (P)
          and then Prefix (P, After, M)
          and then Skipped (P, End_Edge (P, After, M), Edge_Count (P)));
   end Model;

   function Triangulate (P : Point_Array) return Triangle_Array
   with Post => Model.Complete (P, 0, Triangulate'Result);
   function Reference_Triangulate (P : Point_Array) return Triangle_Array
   with Post => Model.Complete (P, 0, Reference_Triangulate'Result);
end Geometry.Delaunay;
