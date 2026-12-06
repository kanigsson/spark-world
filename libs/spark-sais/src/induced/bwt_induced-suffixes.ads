with BWT.Ranks;

package BWT_Induced.Suffixes
  with SPARK_Mode
is
   subtype Positions is BWT.Ranks.Mapping;
   type Lengths is array (Positive range <>) of Natural;
   type Boundaries is array (Positive range <>) of Boolean with Pack;
   No_Boundaries : constant Boundaries (1 .. 0) := [];

   --  A marked position terminates a document. Its byte is ignored and its
   --  empty suffix is included. Equal suffixes sort in document order.
   --  An empty mask denotes an ordinary byte string with an implicit end.
   function Supported (S : String; Stops : Boundaries) return Boolean
   is (BWT.Supported (S)
       and then S'Length < BWT.Max_Length
       and then Stops'First = 1
       and then (Stops'Length = 0
                 or else (Stops'Length = S'Length
                          and then Stops (Stops'Last)
                          and then Stops'Length <= BWT.Max_Length - 257)));

   function Is_Stop (Stops : Boundaries; P : Positive) return Boolean
   is (P in Stops'Range and then Stops (P));

   --  Boundary keys are below all bytes and increase with document order.
   --  The implicit end of an ordinary string precedes every data byte.
   function Key (S : String; Stops : Boundaries; P : Positive) return Natural
   is (if P > S'Last
       then 0
       elsif Is_Stop (Stops, P)
       then P
       else Stops'Length + 1 + Character'Pos (S (P)))
   with Pre => Supported (S, Stops);

   --  The next H bytes exist in both documents and agree.
   function Common
     (S : String; Stops : Boundaries; A, B : Positive; H : Natural)
      return Boolean
   is (H = 0
       or else (H <= S'Last - A + 1
                and then H <= S'Last - B + 1
                and then Common (S, Stops, A, B, H - 1)
                and then not Is_Stop (Stops, A + (H - 1))
                and then not Is_Stop (Stops, B + (H - 1))
                and then S (A + (H - 1)) = S (B + (H - 1))))
   with
     Ghost,
     Pre                =>
       Supported (S, Stops) and then A in S'Range and then B in S'Range,
     Post               =>
       (if Common'Result then H <= S'Last - Positive'Max (A, B) + 1),
     Subprogram_Variant => (Decreases => H);

   --  Wherever the prefixes still agree, the next symbols are ordered.
   function Before
     (S : String; Stops : Boundaries; A, B : Positive) return Boolean
   is (for all H in 0 .. S'Last - Positive'Max (A, B) + 1 =>
         (if Common (S, Stops, A, B, H)
          then Key (S, Stops, A + H) <= Key (S, Stops, B + H)))
   with
     Ghost,
     Pre => Supported (S, Stops) and then A in S'Range and then B in S'Range;

   function Is_Suffix_Array
     (S : String; Stops : Boundaries; SA : Positions) return Boolean
   is (Supported (S, Stops)
       and then SA'Length = S'Length
       and then BWT.Ranks.Permutation (SA)
       and then (for all I in SA'Range =>
                   (for all J in I + 1 .. SA'Last =>
                      Before (S, Stops, SA (I), SA (J)))))
   with Ghost;

   function Is_PLCP
     (S : String; Stops : Boundaries; SA : Positions; PLCP : Lengths)
      return Boolean
   is (PLCP'First = 1
       and then PLCP'Length = S'Length
       and then (for all R in SA'Range =>
                   (if R = 1
                    then PLCP (SA (R)) = 0
                    else
                      (Common (S, Stops, SA (R), SA (R - 1), PLCP (SA (R)))
                       and then not Common
                                      (S,
                                       Stops,
                                       SA (R),
                                       SA (R - 1),
                                       PLCP (SA (R)) + 1)))))
   with Ghost, Pre => Is_Suffix_Array (S, Stops, SA);

   function Suffix_Array (S : String) return Positions
   with
     Global => null,
     Pre    => Supported (S, No_Boundaries),
     Post   => Is_Suffix_Array (S, No_Boundaries, Suffix_Array'Result);

   subtype Workspace_Length is Natural range 0 .. BWT.Max_Length - 1;
   --  Use Workspace_For to size all three dimensions for an image. Its
   --  Storage subtype can be a static object, a component, or an allocator.
   type Workspace (Length, Half, Quarter : Workspace_Length) is
     limited private;
   generic
      Maximum_Length : Workspace_Length;
   package Workspace_For is
      subtype Storage is
        Workspace (Maximum_Length, Maximum_Length / 2, Maximum_Length / 4);
   end Workspace_For;

   function Capacity (Work : Workspace) return Workspace_Length
   is (Natural'Min
         (Work.Length, Natural'Min (2 * Work.Half + 1, 4 * Work.Quarter + 3)));

   --  Storage elements for Workspace_For (Length).Storage on this target.
   function Workspace_Bytes (Length : Workspace_Length) return Natural
   with Global => null;

   procedure Suffix_Array
     (S : String; Work : in out Workspace; Result : out Positions)
   with
     Global => null,
     Pre    =>
       Supported (S, No_Boundaries)
       and then S'Length <= Capacity (Work)
       and then Result'First = 1
       and then Result'Length = S'Length,
     Post   =>
       Capacity (Work) = Capacity (Work)'Old
       and then Is_Suffix_Array (S, No_Boundaries, Result);

   function Generalized_Suffix_Array
     (S : String; Stops : Boundaries) return Positions
   with
     Pre  => Supported (S, Stops),
     Post => Is_Suffix_Array (S, Stops, Generalized_Suffix_Array'Result);

   --  SA must be the suffix array of S under the same document boundaries.
   function Permuted_LCP
     (S : String; SA : Positions; Stops : Boundaries := No_Boundaries)
      return Lengths
   with
     Pre  => Is_Suffix_Array (S, Stops, SA),
     Post => Is_PLCP (S, Stops, SA, Permuted_LCP'Result);

   function LCP (PLCP : Lengths; SA : Positions) return Lengths
   with
     Pre  =>
       PLCP'First = 1
       and then PLCP'Length = SA'Length
       and then BWT.Ranks.Permutation (SA),
     Post =>
       LCP'Result'First = 1
       and then LCP'Result'Length = SA'Length
       and then (for all R in SA'Range => LCP'Result (R) = PLCP (SA (R)));
private
   type Integer_Slots is array (Positive range <>) of Integer;
   type Run_Bounds is record
      First, Last : Positive;
   end record;
   type Run_List is array (Positive range <>) of Run_Bounds;

   type Ranking_Storage (Half, Quarter : Workspace_Length) is limited record
      Positions, Ranks, Keys : Integer_Slots (1 .. Half) := [others => 0];
      Open, Following        : Run_List (1 .. Quarter) := [others => (1, 1)];
   end record
   with Relaxed_Initialization;
   type Workspace (Length, Half, Quarter : Workspace_Length) is limited record
      Rows               : Integer_Slots (1 .. Length) := [others => 0];
      Landmarks, Ordered : Integer_Slots (1 .. Half) := [others => 0];
      Ranking            : Ranking_Storage (Half, Quarter);
   end record;
end BWT_Induced.Suffixes;
