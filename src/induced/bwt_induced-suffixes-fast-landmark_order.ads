with BWT_Induced.Suffixes.Fast.Names;
with BWT_Induced.Suffixes.Fast.Partial;

--  Lift sorted suffixes of the reduced text back to their LMS positions
--  and place each ordered group at the tail of its letter bucket.

private package BWT_Induced.Suffixes.Fast.Landmark_Order
  with SPARK_Mode, Ghost
is
   package D renames Fast.Partial;
   package F renames D.F;
   package O renames D.O;
   package I renames D.I;
   use type O.Relation;

   function Sorted (Text : Numbers; Pos, A : Slots) return Boolean
   is (O.Word (Text)
       and then F.Landmarks (Text, Pos)
       and then Pos'Length > 0
       and then A'First = 1
       and then A'Last = Pos'Last
       and then (for all V of A =>
                   V in Pos (1) .. Text'Last and then F.Seed (Text, V))
       and then (for all P in 2 .. Text'Last =>
                   (if F.Seed (Text, P) then (for some V of A => V = P)))
       and then (for all R in A'Range =>
                   (for all S in R + 1 .. A'Last =>
                      O.Compare (Text, A (R), A (S)) = O.Less)));

   procedure Sorted_Pairs (Text : Numbers; A : Slots)
   with
     Pre  =>
       O.Word (Text)
       and then A'First = 1
       and then A'Last in 1 .. BWT.Max_Length - 1
       and then (for all P of A => P in Text'Range)
       and then (for all J in 1 .. A'Last - 1 =>
                   O.Compare (Text, A (J), A (J + 1)) = O.Less),
     Post =>
       (for all J in A'Range =>
          (for all K in J + 1 .. A'Last =>
             O.Compare (Text, A (J), A (K)) = O.Less));

   procedure From_Names (Text, Reduced : Numbers; Pos, A : Slots)
   with
     Pre  =>
       O.Names_Blocks (Text, Pos, Reduced)
       and then Names.Mapped_Sorted (Reduced, Pos, A, Text'Last / 2),
     Post => Sorted (Text, Pos, A);

   function Cut
     (Text : Numbers; First : Positive; Letter : Natural) return Natural
   is (D.Remaining (Text, First, 1, Letter, I.Landmarks))
   with Pre => D.Valid (Text, First);

   procedure Cut_Order (Text : Numbers; First : Positive; C, High : Natural)
   with
     Pre  => D.Valid (Text, First) and then C <= High,
     Post => Cut (Text, First, C) <= Cut (Text, First, High);

   procedure Within_Cut (Text : Numbers; Pos, A : Slots; Letter : Natural)
   with
     Pre  => Sorted (Text, Pos, A),
     Post =>
       Cut (Text, Pos (1), Letter) <= A'Last
       and then (for all R in A'Range =>
                   ((R <= Cut (Text, Pos (1), Letter))
                    = (Text (A (R)) <= Letter)));

   procedure Count_Letter (Text : Numbers; Pos : Slots; Letter : Positive)
   with
     Pre  =>
       O.Word (Text) and then F.Landmarks (Text, Pos) and then Pos'Length > 0,
     Post =>
       Cut (Text, Pos (1), Letter)
       = Cut (Text, Pos (1), Letter - 1)
         + F.Occ (Text, Pos (1) + 1, Letter, False, True)
         + Boolean'Pos (Text (Pos (1)) = Letter)
       and then F.Occ (Text, 2, Letter, False, True)
                = F.Occ (Text, Pos (1) + 1, Letter, False, True)
                  + Boolean'Pos (Text (Pos (1)) = Letter);
   procedure Same_Seeds (Text : Numbers; Rows, Copy : Slots)
   with
     Pre  =>
       O.Seeded (Text, Rows)
       and then Copy'First = 1
       and then Copy'Last = Rows'Last
       and then Copy = Rows,
     Post => O.Seeded (Text, Copy);

   function Targets
     (Text : Numbers; Pos, A : Slots; Map : Positions) return Boolean
   is (Sorted (Text, Pos, A)
       and then Map'First = 1
       and then Map'Last = A'Last
       and then (for all R in A'Range =>
                   Map (R) in Text'Range
                   and then (declare
                               C : constant Positive := Text (A (R));
                             begin
                               Map (R)
                               = F.Through (Text, 1, C)
                                 - Cut (Text, Pos (1), C)
                                 + R
                               and then Map (R)
                                        in F.Through (Text, 1, C)
                                         - F.Occ (Text, 2, C, False, True)
                                         + 1
                                         .. F.Through (Text, 1, C)))
       and then (for all I in A'Range =>
                   (for all J in I + 1 .. A'Last => Map (I) < Map (J))));

   function Target_Rows (Text : Numbers; Pos, A : Slots) return Positions
   with
     Pre  => Sorted (Text, Pos, A),
     Post => Targets (Text, Pos, A, Target_Rows'Result);

   function Matches (A : Slots; Map : Positions; Rows : Slots) return Boolean
   is (A'First = 1
       and then Map'First = 1
       and then A'Last = Map'Last
       and then Rows'First = 1
       and then (for all I in A'Range =>
                   Map (I) in Rows'Range and then Rows (Map (I)) = A (I))
       and then (for all R in Rows'Range =>
                   (if Rows (R) /= 0
                    then (for some I in Map'Range => Map (I) = R))));

   function Expected
     (Text : Numbers; Pos, A : Slots; Map : Positions) return Slots
   with
     Pre  => Targets (Text, Pos, A, Map),
     Post =>
       Expected'Result'Last = Text'Last
       and then Matches (A, Map, Expected'Result)
       and then O.Seeded (Text, Expected'Result);

   procedure Slice
     (Text                       : Numbers;
      Pos, A                     : Slots;
      Map                        : Positions;
      Rows                       : Slots;
      C, Begin_Seed, Fill, Count : Positive)
   with
     Pre  =>
       Targets (Text, Pos, A, Map)
       and then Matches (A, Map, Rows)
       and then Rows'Last = Text'Last
       and then Begin_Seed = Cut (Text, Pos (1), C - 1) + 1
       and then Count = F.Occ (Text, 2, C, False, True)
       and then Begin_Seed in 1 .. A'Last + 1
       and then Fill
                = (if Begin_Seed = 1 then 1 else Map (Begin_Seed - 1) + 1),
     Post =>
       (declare
          Tail : constant Natural := F.Through (Text, 1, C);
          Lo   : constant Integer := Tail - Count + 1;
        begin
          Lo in Fill .. Rows'Last
          and then Begin_Seed + Count - 1 in A'Range
          and then Map (Begin_Seed + Count - 1) = Tail
          and then (for all R in Fill .. Lo - 1 => Rows (R) = 0)
          and then (for all R in Lo .. Tail =>
                      Rows (R) = A (Begin_Seed + (R - Lo))));
end BWT_Induced.Suffixes.Fast.Landmark_Order;
