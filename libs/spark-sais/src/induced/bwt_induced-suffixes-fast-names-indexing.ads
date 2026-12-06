--  Dense names use the half-position as a compact index. The signs in
--  the sorted list mark the last member of each class.

package BWT_Induced.Suffixes.Fast.Names.Indexing
  with SPARK_Mode
is
   function Distinct_Indices (A, B : Integer) return Boolean
   is (abs A / 2 /= abs B / 2)
   with Ghost, Pre => A > Integer'First and then B > Integer'First;

   function Half_Indices (List : Slots; Capacity : Natural) return Boolean
   is (List'First = 1
       and then List'Last in 1 .. BWT.Max_Length / 2
       and then (for all V of List =>
                   V in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then abs V / 2 in 1 .. Capacity)
       and then (for all J in List'Range =>
                   (for all K in J + 1 .. List'Last =>
                      Distinct_Indices (List (J), List (K)))))
   with Ghost;

   procedure Tagged_Halves (Pos, List : Slots; Capacity : Natural)
   with
     Ghost,
     Pre  => Tagged_Seeds (Pos, List, Capacity),
     Post => Half_Indices (List, Capacity);

   function Marks (List : Slots; R : Natural) return Natural
   is (if R = 0 then 0 else Marks (List, R - 1) + Boolean'Pos (List (R) < 0))
   with
     Ghost,
     Pre                =>
       List'First = 1
       and then List'Last < BWT.Max_Length
       and then R <= List'Last,
     Post               => Marks'Result <= R,
     Subprogram_Variant => (Decreases => R);

   procedure Index_Classes
     (List : Slots; Index : out Slots; Classes : out Natural)
   with
     Relaxed_Initialization => Index,
     Pre                    =>
       Index'First = 1
       and then Index'Last >= 0
       and then Half_Indices (List, Index'Last),
     Post                   =>
       Classes = Marks (List, List'Last)
       and then (for all R in List'Range =>
                   Index (abs List (R) / 2)'Initialized
                   and then Index (abs List (R) / 2) = Marks (List, R - 1));

   procedure Gather (Pos, A : Slots; Rows : out Slots)
   with
     Relaxed_Initialization => Rows,
     Pre                    =>
       A'First = 1
       and then Rows'First = 1
       and then Rows'Last = A'Last
       and then (for all P of A => P in Pos'Range),
     Post                   =>
       Rows'Initialized
       and then (for all R in A'Range => Rows (R) = Pos (A (R)));
   procedure Flip_Ends (List : in out Slots)
   with
     Pre  =>
       List'Last < BWT.Max_Length
       and then (for all V of List =>
                   V in 1 - BWT.Max_Length .. BWT.Max_Length - 1
                   and then V /= 0),
     Post =>
       (for all R in List'Range =>
          abs List (R) = abs List'Old (R)
          and then (List (R) < 0)
                   = (R = List'Last or else List'Old (R + 1) < 0));

   procedure Take_Absolute (List : in out Slots)
   with
     Pre  =>
       (for all V of List => V in 1 - BWT.Max_Length .. BWT.Max_Length - 1),
     Post => (for all R in List'Range => List (R) = abs List'Old (R));

end BWT_Induced.Suffixes.Fast.Names.Indexing;
