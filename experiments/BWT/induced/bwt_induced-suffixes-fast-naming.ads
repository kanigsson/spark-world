with BWT_Induced.Suffixes.Fast.Names.Indexing;
with BWT_Induced.Suffixes.Fast.Names;
with BWT_Induced.Suffixes.Fast.Fragment_Classes;
with BWT_Induced.Suffixes.Fast.Landmark_Order;

--  Relate the signs emitted at LMS class boundaries to the reduced
--  alphabet. Sparse refinement uses class ends and recursion uses dense names.

private package BWT_Induced.Suffixes.Fast.Naming
  with SPARK_Mode, Ghost
is
   package FC renames Fast.Fragment_Classes;
   package LO renames Fast.Landmark_Order;
   package D renames FC.D;
   package F renames D.F;
   package I renames D.I;
   package O renames D.O;
   use type O.Relation;

   function Signed_List
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots)
      return Boolean
   is (O.Word (Text)
       and then F.Landmarks (Text, Pos)
       and then Pos'Length > 0
       and then D.Rows_Of (Text, Pos (1), I.Landmarks, Rows)
       and then List'First = 1
       and then List'Last = Rows'Last
       and then Rows'Last = Pos'Last
       and then (for all R in Rows'Range =>
                   List (R) = FC.Signed (Text, Rows, I.Landmarks, False, R)));

   procedure Check_Tags
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots)
   with
     Pre  => Signed_List (Text, Pos, Rows, List),
     Post => Fast.Names.Tagged_Seeds (Pos, List, Text'Last / 2);

   function Dense
     (Text : Numbers; Rows : Positions; R : Positive) return Positive
   is (FC.Group (Text, Rows, I.Landmarks, True, R))
   with Pre => FC.Usable (Text, Rows) and then R in Rows'Range;

   function Marks (List : Slots; R : Natural) return Natural
   renames Fast.Names.Indexing.Marks;

   procedure Half_Indices
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots)
   with
     Pre  => Signed_List (Text, Pos, Rows, List),
     Post => Fast.Names.Indexing.Half_Indices (List, Text'Last / 2);

   procedure Indexed
     (Text        : Numbers;
      Pos         : Slots;
      Rows        : Positions;
      List, Index : Slots;
      Classes     : Natural)
   with
     Relaxed_Initialization => Index,
     Pre                    =>
       Signed_List (Text, Pos, Rows, List)
       and then Index'First = 1
       and then Index'Last = Text'Last / 2
       and then Fast.Names.Indexing.Half_Indices (List, Index'Last)
       and then Classes = Marks (List, List'Last)
       and then (for all R in List'Range =>
                   Index (abs List (R) / 2)'Initialized
                   and then Index (abs List (R) / 2) = Marks (List, R - 1)),
     Post                   =>
       Classes in 1 .. Pos'Last
       and then (for all J in Pos'Range =>
                   (declare
                      R : constant Natural :=
                        D.Row (Text, Pos (1), Pos (J), I.Landmarks);
                    begin
                      R in Rows'Range
                      and then Pos (J) / 2 in Index'Range
                      and then Index (Pos (J) / 2)'Initialized
                      and then Index (Pos (J) / 2) in 0 .. Classes - 1
                      and then Dense (Text, Rows, R)
                               = Index (Pos (J) / 2) + 1));
   procedure Labels
     (Text : Numbers;
      Pos  : Slots;
      Rows : Positions;
      List : Slots;
      R    : Positive)
   with
     Pre                =>
       Signed_List (Text, Pos, Rows, List) and then R in Rows'Range,
     Post               =>
       Marks (List, R - 1) + 1 = Dense (Text, Rows, R)
       and then Dense (Text, Rows, R) <= Marks (List, List'Last),
     Subprogram_Variant => (Decreases => R);

   function Name_At
     (Text   : Numbers;
      Rows   : Positions;
      List   : Slots;
      R      : Positive;
      By_End : Boolean) return Positive
   is (if By_End
       then Fast.Names.End_Of_Group (List, R)
       else Dense (Text, Rows, R))
   with
     Pre =>
       FC.Usable (Text, Rows)
       and then List'First = 1
       and then List'Last = Rows'Last
       and then R in Rows'Range;

   procedure Link
     (Text : Numbers;
      Pos  : Slots;
      Rows : Positions;
      List : Slots;
      J    : Positive)
   with
     Pre  => Signed_List (Text, Pos, Rows, List) and then J in Pos'Range,
     Post =>
       (for all V of List => V in 1 - BWT.Max_Length .. BWT.Max_Length - 1)
       and then (for some V of List => abs V = Pos (J))
       and then D.Row (Text, Pos (1), Pos (J), I.Landmarks) in Rows'Range
       and then Rows (D.Row (Text, Pos (1), Pos (J), I.Landmarks)) = Pos (J)
       and then Fast.Names.Signed_Row (List, Pos (J))
                = D.Row (Text, Pos (1), Pos (J), I.Landmarks);

   procedure Blocks
     (Text, Reduced : Numbers;
      Pos           : Slots;
      Rows          : Positions;
      List          : Slots;
      By_End        : Boolean)
   with
     Pre  =>
       Signed_List (Text, Pos, Rows, List)
       and then Reduced'First = 1
       and then Reduced'Last = Pos'Last
       and then (for all J in Pos'Range =>
                   (declare
                      R : constant Natural :=
                        D.Row (Text, Pos (1), Pos (J), I.Landmarks);
                    begin
                      R in Rows'Range
                      and then Reduced (J)
                               = Name_At (Text, Rows, List, R, By_End))),
     Post => O.Names_Blocks (Text, Pos, Reduced);

   procedure Initial_Blocks
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots)
   with
     Pre  =>
       Signed_List (Text, Pos, Rows, List)
       and then Fast.Names.Tagged_Seeds (Pos, List, Text'Last / 2),
     Post =>
       O.Names_Blocks
         (Text, Pos, Fast.Names.Initial_Text (Pos, List, Text'Last / 2));
   procedure Unique
     (Text : Numbers; Pos : Slots; Rows : Positions; List, Ordered : Slots)
   with
     Pre  =>
       Signed_List (Text, Pos, Rows, List)
       and then Marks (List, List'Last) = List'Last
       and then Ordered'First = 1
       and then Ordered'Last = List'Last
       and then (for all J in Ordered'Range => Ordered (J) = abs List (J)),
     Post => LO.Sorted (Text, Pos, Ordered);
end BWT_Induced.Suffixes.Fast.Naming;
