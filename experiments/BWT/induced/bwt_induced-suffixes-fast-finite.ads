private package BWT_Induced.Suffixes.Fast.Finite
  with SPARK_Mode, Ghost
is
   function Sorted (Text : Numbers; SA : Slots) return Boolean
   is (Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then (for all P of SA => P in Text'Range)
       and then (for all I in SA'Range =>
                   (for all J in I + 1 .. SA'Last =>
                      SA (I) /= SA (J)
                      and then Finite_LE (Text, SA (I), SA (J)))));

   --  An L suffix is greater than its immediate successor. The implicit
   --  end is smaller than every input symbol.
   function L_Type (Text : Numbers; P : Positive) return Boolean
   is (P = Text'Last
       or else Text (P) > Text (P + 1)
       or else (Text (P) = Text (P + 1) and then L_Type (Text, P + 1)))
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in Text'Range,
     Subprogram_Variant => (Decreases => Text'Last - P);

   function Seed (Text : Numbers; P : Positive) return Boolean
   is (not L_Type (Text, P) and then L_Type (Text, P - 1))
   with
     Pre =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last;

   function Seeds (Text : Numbers; P : Positive) return Natural
   is (if P > Text'Last
       then 0
       else Seeds (Text, P + 1) + Boolean'Pos (Seed (Text, P)))
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1,
     Post               =>
       (if P <= Text'Last
        then
          2 * Seeds'Result
          <= Text'Last - P + Boolean'Pos (L_Type (Text, P - 1))),
     Subprogram_Variant => (Decreases => Text'Last - P);

   function Landmarks (Text : Numbers; Pos : Slots) return Boolean
   is (Text'First = 1
       and then Text'Length in 2 .. BWT.Max_Length - 1
       and then Pos'First = 1
       and then Pos'Last = Seeds (Text, 2)
       and then (for all I in Pos'Range =>
                   Pos (I) in 2 .. Text'Last
                   and then Seed (Text, Pos (I))
                   and then Seeds (Text, Pos (I) + 1) = Pos'Last - I)
       and then (for all I in 1 .. Pos'Last - 1 => Pos (I) + 1 < Pos (I + 1))
       and then (for all P in 2 .. Text'Last =>
                   (if Seed (Text, P)
                    then
                      Seeds (Text, P + 1) < Pos'Length
                      and then Pos (Pos'Last - Seeds (Text, P + 1)) = P)));

   function Occ
     (Text : Numbers; P : Positive; Letter : Natural; L, Prev : Boolean)
      return Natural
   is (if P > Text'Last
       then 0
       else
         Occ (Text, P + 1, Letter, L, Prev)
         + Boolean'Pos
             (Text (P) = Letter
              and then L_Type (Text, P) = L
              and then L_Type (Text, P - 1) = Prev))
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1,
     Post               => Occ'Result <= Text'Last - P + 1,
     Subprogram_Variant => (Decreases => Text'Last - P);

   procedure Count_Suffix
     (Text : Numbers; A, B : Positive; Letter : Natural; L, Prev : Boolean)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then A in 2 .. B
       and then B <= Text'Last + 1,
     Post               =>
       Occ (Text, A, Letter, L, Prev) >= Occ (Text, B, Letter, L, Prev),
     Subprogram_Variant => (Decreases => B - A);

   --  Count lifted letters in 1 .. Limit, including the first position.
   function Through
     (Text : Numbers; P : Positive; Limit : Natural) return Natural
   is (if P > Text'Last
       then 0
       else
         Through (Text, P + 1, Limit) + Boolean'Pos (Text (P) in 1 .. Limit))
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P <= Text'Last + 1,
     Post               =>
       Through'Result <= Text'Last - P + 1
       and then (if Limit = 0 then Through'Result = 0),
     Subprogram_Variant => (Decreases => Text'Last - P);

   procedure Next_Bucket (Text : Numbers; P, Letter : Positive)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1,
     Post               =>
       Through (Text, P, Letter)
       = Through (Text, P, Letter - 1)
         + Occ (Text, P, Letter, True, True)
         + Occ (Text, P, Letter, True, False)
         + Occ (Text, P, Letter, False, True)
         + Occ (Text, P, Letter, False, False),
     Subprogram_Variant => (Decreases => Text'Last - P);

   type Queue_Kind is (Left, Right, Seeds_Only);

   function In_Queue
     (Text : Numbers; P : Positive; Kind : Queue_Kind) return Boolean
   is (case Kind is
         when Left       => L_Type (Text, P - 1),
         when Right      => not L_Type (Text, P - 1),
         when Seeds_Only => Seed (Text, P))
   with
     Pre =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last;

   function Population
     (Text : Numbers; P : Positive; Limit : Natural; Kind : Queue_Kind)
      return Natural
   is (if P > Text'Last
       then 0
       else
         Population (Text, P + 1, Limit, Kind)
         + Boolean'Pos
             (Text (P) in 1 .. Limit and then In_Queue (Text, P, Kind)))
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1,
     Post               =>
       Population'Result <= Text'Last - P + 1
       and then (if Limit = 0 then Population'Result = 0),
     Subprogram_Variant => (Decreases => Text'Last - P);

   procedure Next_Queue_Bucket (Text : Numbers; P, Letter : Positive)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1,
     Post               =>
       Population (Text, P, Letter, Left)
       = Population (Text, P, Letter - 1, Left)
         + Occ (Text, P, Letter, True, True)
         + Occ (Text, P, Letter, False, True)
       and then Population (Text, P, Letter, Right)
                = Population (Text, P, Letter - 1, Right)
                  + Occ (Text, P, Letter, True, False)
                  + Occ (Text, P, Letter, False, False)
       and then Population (Text, P, Letter, Seeds_Only)
                = Population (Text, P, Letter - 1, Seeds_Only)
                  + Occ (Text, P, Letter, False, True),
     Subprogram_Variant => (Decreases => Text'Last - P);

   procedure Queue_Totals (Text : Numbers; P, Limit : Positive)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1
       and then (for all V of Text => V in 1 .. Limit),
     Post               =>
       Population (Text, P, Limit, Left) + Population (Text, P, Limit, Right)
       = Text'Last - P + 1
       and then Population (Text, P, Limit, Seeds_Only) = Seeds (Text, P)
       and then Seeds (Text, P) <= Population (Text, P, Limit, Left),
     Subprogram_Variant => (Decreases => Text'Last - P);

   --  Move a bucket cursor across a text interval with no LMS position.
   procedure Seed_Interval (Text : Numbers; A, B : Positive; Letter : Natural)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then A in 2 .. B
       and then B <= Text'Last + 1,
     Post               =>
       Seeds (Text, A) >= Seeds (Text, B)
       and then (if Seeds (Text, A) = Seeds (Text, B)
                 then
                   Occ (Text, A, Letter, False, True)
                   = Occ (Text, B, Letter, False, True)),
     Subprogram_Variant => (Decreases => B - A);

   procedure Population_Order
     (Text : Numbers; P : Positive; Low, High : Natural; Kind : Queue_Kind)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then P in 2 .. Text'Last + 1
       and then Low <= High,
     Post               =>
       Population (Text, P, Low, Kind) <= Population (Text, P, High, Kind),
     Subprogram_Variant => (Decreases => Text'Last - P);

   function Seed_Cursor
     (Text : Numbers; First, From, Letter : Positive) return Integer
   is (Population (Text, First + 1, Letter, Left)
       - Occ (Text, From, Letter, False, True))
   with
     Pre =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then First in 2 .. Text'Last
       and then From in 2 .. Text'Last + 1;

   procedure Seed_Row (Text : Numbers; First, P : Positive)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then First in 2 .. Text'Last
       and then P in First + 1 .. Text'Last
       and then Text (P) > 0
       and then Seed (Text, P),
     Post =>
       Seed_Cursor (Text, First, P + 1, Text (P))
       in Population (Text, First + 1, Text (P) - 1, Left)
        + 1
        .. Population (Text, First + 1, Text (P), Left);

   procedure Separate_Seeds (Text : Numbers; First, P, Q : Positive)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then First in 2 .. Text'Last
       and then P in First + 1 .. Text'Last
       and then Q in P + 1 .. Text'Last
       and then Text (P) > 0
       and then Text (Q) > 0
       and then Seed (Text, P)
       and then Seed (Text, Q),
     Post =>
       Seed_Cursor (Text, First, P + 1, Text (P))
       /= Seed_Cursor (Text, First, Q + 1, Text (Q));

   function Ends_Through (Stops : Boundaries; P : Natural) return Natural
   is (if P = 0
       then 0
       else Ends_Through (Stops, P - 1) + Boolean'Pos (Stops (P)))
   with
     Pre                =>
       Stops'First = 1
       and then Stops'Length < BWT.Max_Length
       and then P <= Stops'Length,
     Post               => Ends_Through'Result <= P,
     Subprogram_Variant => (Decreases => P);

   procedure Count_Order (Stops : Boundaries; A, B : Natural)
   with
     Pre                =>
       Stops'First = 1
       and then Stops'Length < BWT.Max_Length
       and then A <= B
       and then B <= Stops'Length,
     Post               =>
       Ends_Through (Stops, A) <= Ends_Through (Stops, B)
       and then (if A < B and then Stops (B)
                 then Ends_Through (Stops, A) < Ends_Through (Stops, B)),
     Subprogram_Variant => (Decreases => B);

   function Compact
     (S : String; Stops : Boundaries; Docs : Natural; P : Positive)
      return Natural
   is (if P > S'Last
       then 0
       elsif Is_Stop (Stops, P)
       then Ends_Through (Stops, P)
       else Docs + 1 + Character'Pos (S (P)))
   with Pre => Supported (S, Stops) and then Docs <= Stops'Length;

   procedure Decode
     (S      : String;
      Stops  : Boundaries;
      Docs   : Natural;
      Text   : Numbers;
      SA     : Slots;
      Result : Positions)
   with
     Pre  =>
       Supported (S, Stops)
       and then Docs = Ends_Through (Stops, Stops'Length)
       and then Sorted (Text, SA)
       and then Text'Length = S'Length
       and then Result'First = 1
       and then Result'Length = S'Length
       and then (for all I in S'Range =>
                   Text (I) = Compact (S, Stops, Docs, I))
       and then (for all R in Result'Range => Result (R) = SA (R)),
     Post => Is_Suffix_Array (S, Stops, Result);
end BWT_Induced.Suffixes.Fast.Finite;
