with BWT_Induced.Suffixes.Fast.Finite;

private package BWT_Induced.Suffixes.Fast.Order
  with SPARK_Mode, Ghost
is
   type Relation is (Less, Equal, Greater);

   function Word (Text : Numbers) return Boolean
   is (Text'First = 1
       and then Text'Length < BWT.Max_Length
       and then (for all V of Text => V > 0));

   --  Compare from the first letter, including the implicit end at N + 1.
   function Compare (Text : Numbers; A, B : Positive) return Relation
   is (if A = B
       then Equal
       elsif A > Text'Last
       then Less
       elsif B > Text'Last
       then Greater
       elsif Text (A) < Text (B)
       then Less
       elsif Text (A) > Text (B)
       then Greater
       else Compare (Text, A + 1, B + 1))
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Post               => (Compare'Result = Equal) = (A = B),
     Subprogram_Variant => (Decreases => Text'Last - A);

   procedure Finite_Order (Text : Numbers; A, B : Positive)
   with
     Pre  => Word (Text) and then A in Text'Range and then B in Text'Range,
     Post => Finite_LE (Text, A, B) = (Compare (Text, A, B) /= Greater);

   procedure Class_Order (Text : Numbers; P : Positive)
   with
     Pre                => Word (Text) and then P in Text'Range,
     Post               =>
       Finite.L_Type (Text, P) = (Compare (Text, P, P + 1) = Greater),
     Subprogram_Variant => (Decreases => Text'Last - P);

   procedure Reverse_Order (Text : Numbers; A, B : Positive)
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Post               =>
       (Compare (Text, A, B) = Less) = (Compare (Text, B, A) = Greater)
       and then (Compare (Text, A, B) = Greater)
                = (Compare (Text, B, A) = Less),
     Subprogram_Variant => (Decreases => Text'Last - A);

   procedure Transitive (Text : Numbers; A, B, C : Positive)
   with
     Pre                =>
       Word (Text)
       and then A <= Text'Last + 1
       and then B <= Text'Last + 1
       and then C <= Text'Last + 1
       and then Compare (Text, A, B) /= Greater
       and then Compare (Text, B, C) /= Greater,
     Post               => Compare (Text, A, C) /= Greater,
     Subprogram_Variant => (Decreases => Text'Last - A);

   --  At an equal first letter the L run ends in a smaller letter and the
   --  S run ends in a larger one. This orders the two parts of a bucket.
   procedure Phase_Order (Text : Numbers; A, B : Positive)
   with
     Pre                =>
       Word (Text)
       and then A in Text'Range
       and then B in Text'Range
       and then Text (A) = Text (B)
       and then Finite.L_Type (Text, A)
       and then not Finite.L_Type (Text, B),
     Post               => Compare (Text, A, B) = Less,
     Subprogram_Variant => (Decreases => Text'Last - A);

   --  The block includes its ending LMS letter. Incoming_L starts false
   --  when comparing complete LMS blocks. It starts true when the current
   --  position supplies a seed to the forward induction.
   function Endpoint
     (Text : Numbers; P : Positive; Incoming_L : Boolean) return Positive
   is (if P > Text'Last
         or else (Incoming_L and then not Finite.L_Type (Text, P))
       then P
       else Endpoint (Text, P + 1, Finite.L_Type (Text, P)))
   with
     Pre                => Word (Text) and then P <= Text'Last + 1,
     Post               => Endpoint'Result in P .. Text'Last + 1,
     Subprogram_Variant => (Decreases => Text'Last - P);

   function Fragment
     (Text : Numbers; A, B : Positive; Incoming_L : Boolean) return Relation
   is (if A = B
       then Equal
       elsif A > Text'Last
       then Less
       elsif B > Text'Last
       then Greater
       elsif Text (A) < Text (B)
       then Less
       elsif Text (A) > Text (B)
       then Greater
       elsif Finite.L_Type (Text, A) /= Finite.L_Type (Text, B)
       then (if Finite.L_Type (Text, A) then Less else Greater)
       elsif Incoming_L and then not Finite.L_Type (Text, A)
       then Equal
       else Fragment (Text, A + 1, B + 1, Finite.L_Type (Text, A)))
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Subprogram_Variant => (Decreases => Text'Last - A);

   function Reverse_Of (R : Relation) return Relation
   is (case R is
         when Less    => Greater,
         when Equal   => Equal,
         when Greater => Less);

   procedure Fragment_Reverse
     (Text : Numbers; A, B : Positive; Incoming_L : Boolean)
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Post               =>
       Fragment (Text, B, A, Incoming_L)
       = Reverse_Of (Fragment (Text, A, B, Incoming_L)),
     Subprogram_Variant => (Decreases => Text'Last - A);

   procedure Fragment_Transitive
     (Text : Numbers; A, B, C : Positive; Incoming_L : Boolean)
   with
     Pre                =>
       Word (Text)
       and then A <= Text'Last + 1
       and then B <= Text'Last + 1
       and then C <= Text'Last + 1
       and then Fragment (Text, A, B, Incoming_L) /= Greater
       and then Fragment (Text, B, C, Incoming_L) /= Greater,
     Post               =>
       Fragment (Text, A, C, Incoming_L)
       = (if Fragment (Text, A, B, Incoming_L) = Less
            or else Fragment (Text, B, C, Incoming_L) = Less
          then Less
          else Equal),
     Subprogram_Variant => (Decreases => Text'Last - A);

   procedure Block_Order
     (Text : Numbers; A, B : Positive; Incoming_L : Boolean)
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Post               =>
       (if Fragment (Text, A, B, Incoming_L) /= Equal
        then Compare (Text, A, B) = Fragment (Text, A, B, Incoming_L)
        else
          Endpoint (Text, A, Incoming_L) - A
          = Endpoint (Text, B, Incoming_L) - B
          and then Compare (Text, A, B)
                   = Compare
                       (Text,
                        Endpoint (Text, A, Incoming_L),
                        Endpoint (Text, B, Incoming_L))),
     Subprogram_Variant => (Decreases => Text'Last - A);

   function Original_Position
     (Text : Numbers; Pos : Slots; I : Positive) return Positive
   is (if I > Pos'Last then Text'Last + 1 else Pos (I))
   with
     Pre  => Finite.Landmarks (Text, Pos) and then I <= Pos'Last + 1,
     Post => Original_Position'Result <= Text'Last + 1;

   procedure Next_Endpoint (Text : Numbers; Pos : Slots; I : Positive)
   with
     Pre  =>
       Word (Text)
       and then Finite.Landmarks (Text, Pos)
       and then I in Pos'Range,
     Post =>
       Endpoint (Text, Pos (I), False) = Original_Position (Text, Pos, I + 1);

   function Names_Blocks
     (Text : Numbers; Pos : Slots; Names : Numbers) return Boolean
   is (Word (Text)
       and then Finite.Landmarks (Text, Pos)
       and then Word (Names)
       and then Names'Last = Pos'Last
       and then (for all I in Pos'Range =>
                   (for all J in Pos'Range =>
                      Fragment (Text, Pos (I), Pos (J), False)
                      = (if Names (I) < Names (J)
                         then Less
                         elsif Names (I) > Names (J)
                         then Greater
                         else Equal))));

   --  Sorting the reduced text orders the corresponding full suffixes.
   procedure Reduce_Order
     (Text : Numbers; Pos : Slots; Names : Numbers; I, J : Positive)
   with
     Pre                =>
       Names_Blocks (Text, Pos, Names)
       and then I <= Pos'Last + 1
       and then J <= Pos'Last + 1,
     Post               =>
       Compare (Names, I, J)
       = Compare
           (Text,
            Original_Position (Text, Pos, I),
            Original_Position (Text, Pos, J)),
     Subprogram_Variant => (Decreases => Pos'Last - I);

   --  Occupied rows are the distinct sorted LMS suffixes at bucket tails.
   function Seeded (Text : Numbers; SA : Slots) return Boolean
   is (Word (Text)
       and then Text'Length >= 2
       and then SA'First = 1
       and then SA'Last = Text'Last
       and then (for all I in SA'Range =>
                   (if SA (I) /= 0
                    then
                      SA (I) in 2 .. Text'Last
                      and then Finite.Seed (Text, SA (I))
                      and then I <= Finite.Through (Text, 1, Text (SA (I)))
                      and then I
                               > Finite.Through (Text, 1, Text (SA (I)))
                                 - Finite.Occ
                                     (Text, 2, Text (SA (I)), False, True)))
       and then (for all I in SA'Range =>
                   (for all J in I + 1 .. SA'Last =>
                      (if SA (I) /= 0 and then SA (J) /= 0
                       then Compare (Text, SA (I), SA (J)) = Less)))
       and then (for all P in 2 .. Text'Last =>
                   (if Finite.Seed (Text, P)
                    then (for some R of SA => R = P))));
end BWT_Induced.Suffixes.Fast.Order;
