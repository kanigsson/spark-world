package body BWT_Induced.Suffixes.Fast.Rounds
  with SPARK_Mode
is
   use type Groups.Group;

   procedure Initial
     (Pos, List, A, Rank : Slots;
      Capacity           : Natural;
      Work               : Groups.Group_List;
      Used               : Natural) is
   begin
      pragma Assert (Permutation (A));
      for I in A'Range loop
         for J in I .. A'Last loop
            Names.Group_Relation (List, I, J);
            pragma
              Loop_Invariant
                (for all Q in I .. J =>
                   Rank (A (I)) <= Rank (A (Q))
                   and then ((Q <= Rank (A (I)))
                             = (Rank (A (I)) = Rank (A (Q)))));
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P .. A'Last =>
                   Rank (A (P)) <= Rank (A (Q))
                   and then ((Q <= Rank (A (P)))
                             = (Rank (A (P)) = Rank (A (Q))))));
      end loop;
      pragma Assert (Classes (A, Rank));
   end Initial;

   procedure Done
     (Text    : Numbers;
      A, Rank : Slots;
      Work    : Groups.Group_List;
      Width   : Positive) is
   begin
      for I in A'Range loop
         for J in I + 1 .. A'Last loop
            pragma Assert (Rank (A (I)) < Rank (A (J)));
            pragma
              Assert
                (Prefixes.Prefix (Text, A (I), A (J), Width) = Order.Less);
            Prefixes.Decided_Prefix (Text, A (I), A (J), Width);
            Order.Finite_Order (Text, A (I), A (J));
            pragma
              Loop_Invariant
                (for all Q in I + 1 .. J => Finite_LE (Text, A (I), A (Q)));
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P + 1 .. A'Last =>
                   Finite_LE (Text, A (P), A (Q))));
      end loop;
   end Done;

   procedure Ties_Short
     (Text    : Numbers;
      A, Rank : Slots;
      Work    : Groups.Group_List;
      Used    : Positive;
      Width   : Positive)
   is
      I : constant Positive := Work (1).First;
      J : constant Positive := Work (1).Last;
   begin
      if Width >= A'Length then
         pragma Assert (A (I) /= A (J));
         pragma Assert (Rank (A (I)) = Rank (A (J)));
         Prefixes.Full_Prefix (Text, A (I), A (J), Width);
         pragma Assert (Order.Compare (Text, A (I), A (J)) = Order.Equal);
      end if;
   end Ties_Short;

   procedure Extend (Text : Numbers; Before, After : Slots; Width : Positive)
   is
   begin
      for I in Before'Range loop
         for J in Before'Range loop
            Prefixes.Double_Keys (Text, Before, I, J, Width);
            pragma
              Loop_Invariant
                (for all Q in 1 .. J =>
                   Prefixes.Numeric_Order (After (I), After (Q))
                   = Prefixes.Prefix (Text, I, Q, 2 * Width));
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in Before'Range =>
                   Prefixes.Numeric_Order (After (P), After (Q))
                   = Prefixes.Prefix (Text, P, Q, 2 * Width)));
      end loop;
   end Extend;

   function Group_Keys
     (A, Rank, Key : Slots; G : Groups.Group; Span : Positive) return Boolean
   is (A'First = 1
       and then Key'First = 1
       and then Key'Last = A'Last
       and then Rank'First = 1
       and then Rank'Last = A'Last
       and then G.Last <= A'Last
       and then (for all R of Rank => R in Rank'Range)
       and then (for all I in G.First .. G.Last =>
                   A (I) in Rank'Range
                   and then Key (I)'Initialized
                   and then Key (I) = Prefixes.Second (Rank, A (I), Span)))
   with Ghost, Relaxed_Initialization => Key;

   function Group_Ordered (Key : Slots; G : Groups.Group) return Boolean
   is (G.First >= Key'First
       and then G.Last <= Key'Last
       and then Key (G.First .. G.Last)'Initialized
       and then Pairs.Ascending (Key (G.First .. G.Last), G.First, G.Last))
   with Ghost, Relaxed_Initialization => Key;

   function Keyed
     (A, Rank, Key : Slots;
      Open         : Groups.Group_List;
      Count        : Natural;
      Span         : Positive) return Boolean
   is (Active (A, Rank, Open, Count)
       and then Key'First = 1
       and then Key'Last = A'Last
       and then (for all G in 1 .. Count =>
                   Group_Keys (A, Rank, Key, Open (G), Span)))
   with Ghost, Relaxed_Initialization => (Key, Open);

   procedure Read_Keys
     (A, Rank : Slots;
      Open    : Groups.Group_List;
      Count   : Natural;
      Span    : Positive;
      Key     : out Slots)
   with
     Relaxed_Initialization => (Open, Key),
     Pre                    =>
       Active (A, Rank, Open, Count)
       and then Span <= A'Last
       and then Key'First = 1
       and then Key'Last = A'Last,
     Post                   => Keyed (A, Rank, Key, Open, Count, Span)
   is
   begin
      for G in 1 .. Count loop
         for I in Open (G).First .. Open (G).Last loop
            declare
               P : constant Natural := A (I) + Span;
            begin
               Key (I) := (if P <= Rank'Last then Rank (P) else 0);
            end;
            pragma
              Loop_Invariant
                (for all J in Open (G).First .. I =>
                   Key (J)'Initialized
                   and then Key (J) = Prefixes.Second (Rank, A (J), Span));
            pragma
              Loop_Invariant
                (for all H in 1 .. G - 1 =>
                   (for all J in Open (H).First .. Open (H).Last =>
                      Key (J)'Initialized
                      and then Key (J) = Prefixes.Second (Rank, A (J), Span)));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. G =>
                (for all J in Open (H).First .. Open (H).Last =>
                   Key (J)'Initialized
                   and then Key (J) = Prefixes.Second (Rank, A (J), Span)));
      end loop;
   end Read_Keys;

   procedure Sort_Group
     (A, Key : in out Slots; Rank : Slots; Span : Positive; Class : Positive)
   with
     Inline,
     Pre  =>
       A'Length >= 2
       and then A'Last < BWT.Max_Length
       and then Key'First = A'First
       and then Key'Last = A'Last
       and then Pairs.Distinct (A)
       and then Rank'First = 1
       and then Rank'Last < BWT.Max_Length
       and then (for all V of Rank => V in Rank'Range)
       and then (for all I in A'Range =>
                   A (I) in Rank'Range
                   and then Rank (A (I)) = Class
                   and then Key (I) = Prefixes.Second (Rank, A (I), Span)),
     Post =>
       Pairs.Distinct (A)
       and then Pairs.Ascending (Key, Key'First, Key'Last)
       and then (for all I in A'Range =>
                   A (I) in Rank'Range
                   and then Rank (A (I)) = Class
                   and then Key (I) = Prefixes.Second (Rank, A (I), Span))
       and then (for all P of A => (for some Q of A'Old => P = Q))
       and then (for all P of A'Old => (for some Q of A => P = Q))
   is
   begin
      Pairs.Sort (A, Key);
   end Sort_Group;

   function Locate (A : Slots; V : Integer) return Positive
   with
     Ghost,
     Pre  => A'Last < BWT.Max_Length and then (for some Q of A => Q = V),
     Post => Locate'Result in A'Range and then A (Locate'Result) = V
   is
   begin
      for I in A'Range loop
         if A (I) = V then
            return I;
         end if;
         pragma Loop_Invariant (for all J in A'First .. I => A (J) /= V);
      end loop;
      return A'First;
   end Locate;

   procedure Slice_Permutation (Before, After : Slots; Lo, Hi : Positive)
   with
     Ghost,
     Pre  =>
       Permutation (Before)
       and then After'First = 1
       and then After'Last = Before'Last
       and then Lo in 1 .. Hi
       and then Hi <= Before'Last
       and then Pairs.Distinct (After (Lo .. Hi))
       and then (for all I in After'Range =>
                   (if I not in Lo .. Hi then Before (I) = After (I)))
       and then (for all P of After (Lo .. Hi) =>
                   (for some Q of Before (Lo .. Hi) => P = Q))
       and then (for all P of Before (Lo .. Hi) =>
                   (for some Q of After (Lo .. Hi) => P = Q)),
     Post => Permutation (After)
   is
      function Source (I : Positive) return Positive
      is (if I in Lo .. Hi then Locate (Before (Lo .. Hi), After (I)) else I)
      with
        Pre  =>
          I in After'Range
          and then Before'First = After'First
          and then Before'Last = After'Last
          and then Lo in Before'Range
          and then Hi in Lo .. Before'Last
          and then Hi < BWT.Max_Length
          and then (if I in Lo .. Hi
                    then (for some Q of Before (Lo .. Hi) => After (I) = Q)
                    else After (I) = Before (I)),
        Post =>
          Source'Result in Before'Range
          and then After (I) = Before (Source'Result)
          and then ((I in Lo .. Hi) = (Source'Result in Lo .. Hi));
   begin
      for I in After'Range loop
         declare
            P : constant Positive := Source (I);
         begin
            for J in I + 1 .. After'Last loop
               if (I in Lo .. Hi) /= (J in Lo .. Hi) then
                  pragma
                    Assert
                      (if J in Lo .. Hi
                         then
                           (for some Q of Before (Lo .. Hi) => Q = After (J)));
                  pragma Assert (P /= Source (J));
                  pragma Assert (Before (P) /= Before (Source (J)));
               end if;
               pragma
                 Loop_Invariant
                   (for all Y in I + 1 .. J => After (I) /= After (Y));
            end loop;
         end;
         pragma
           Loop_Invariant
             (for all X in 1 .. I =>
                After (X) in After'Range
                and then (for all Y in X + 1 .. After'Last =>
                            After (X) /= After (Y)));
      end loop;
   end Slice_Permutation;

   procedure Order_Groups
     (A     : in out Slots;
      Rank  : Slots;
      Open  : Groups.Group_List;
      Count : Natural;
      Span  : Positive;
      Key   : in out Slots)
   with
     Relaxed_Initialization => (Open, Key),
     Pre                    => Keyed (A, Rank, Key, Open, Count, Span),
     Post                   =>
       Keyed (A, Rank, Key, Open, Count, Span)
       and then (for all I in A'Range => Rank (A (I)) = Rank (A'Old (I)))
       and then (for all G in 1 .. Count => Group_Ordered (Key, Open (G)))
   is
   begin
      Groups.Disjoint (Open, Count, A'Last);
      for G in 1 .. Count loop
         pragma Loop_Invariant (Keyed (A, Rank, Key, Open, Count, Span));
         pragma
           Loop_Invariant
             (for all I in A'Range => Rank (A (I)) = Rank (A'Loop_Entry (I)));
         pragma
           Loop_Invariant
             (for all H in 1 .. G - 1 => Group_Ordered (Key, Open (H)));
         declare
            Lo      : constant Positive := Open (G).First;
            Hi      : constant Positive := Open (G).Last;
            Before  : constant Slots (A'Range) := A
            with Ghost;
            Old_Key : constant Slots (Key'Range) := Key
            with Ghost, Relaxed_Initialization;
         begin
            pragma Assert (for all I in Lo .. Hi => Rank (A (I)) = Hi);
            pragma Assert (for all I in Lo .. Hi => Before (I) = A (I));
            Sort_Group (A (Lo .. Hi), Key (Lo .. Hi), Rank, Span, Hi);
            pragma
              Assert
                (for all P of A (Lo .. Hi) =>
                   (for some Q of Before (Lo .. Hi) => P = Q));
            Slice_Permutation (Before, A, Lo, Hi);
            pragma
              Assert
                (for all I in A'Range => Rank (A (I)) = Rank (Before (I)));
            pragma Assert (Active (A, Rank, Open, Count));
            for H in 1 .. Count loop
               declare
                  L : constant Positive := Open (H).First;
                  U : constant Positive := Open (H).Last;
               begin
                  if H /= G then
                     pragma Assert (U < Lo or else Hi < L);
                     pragma
                       Assert
                         (for all J in L .. U =>
                            Key (J)'Initialized
                            and then Key (J) = Old_Key (J)
                            and then A (J) = Before (J));
                     if H < G then
                        Pairs.Same_Order
                          (Old_Key (L .. U), Key (L .. U), L, U);
                     end if;
                  end if;
                  pragma Assert (Group_Keys (A, Rank, Key, Open (H), Span));
                  pragma Assert (if H <= G then Group_Ordered (Key, Open (H)));
               end;
               pragma
                 Loop_Invariant
                   (for all D in 1 .. H =>
                      Group_Keys (A, Rank, Key, Open (D), Span));
               pragma
                 Loop_Invariant
                   (for all D in 1 .. H =>
                      (if D <= G then Group_Ordered (Key, Open (D))));
            end loop;
         end;
      end loop;
   end Order_Groups;

   function Run_End (Key : Slots; I : Positive) return Positive
   is (if I = Key'Last or else Key (I) /= Key (I + 1)
       then I
       else Run_End (Key, I + 1))
   with
     Ghost,
     Pre                => Key'Last < BWT.Max_Length and then I in Key'Range,
     Post               => Run_End'Result in I .. Key'Last,
     Subprogram_Variant => (Decreases => Key'Last - I);

   procedure Run_Relation (Key : Slots; I, J : Positive)
   with
     Ghost,
     Pre                =>
       Key'Last < BWT.Max_Length
       and then I in Key'Range
       and then J in I .. Key'Last
       and then Pairs.Ascending (Key, Key'First, Key'Last),
     Post               =>
       Run_End (Key, I) <= Run_End (Key, J)
       and then ((Run_End (Key, I) = Run_End (Key, J)) = (Key (I) = Key (J)))
       and then ((J <= Run_End (Key, I)) = (Key (I) = Key (J))),
     Subprogram_Variant => (Decreases => J - I)
   is
   begin
      if I < J then
         Run_Relation (Key, I + 1, J);
      end if;
   end Run_Relation;

   function Starts_Run (Key : Slots; I : Positive) return Boolean
   is (I = Key'First or else Key (I) /= Key (I - 1))
   with Ghost, Pre => I in Key'Range;

   procedure Assign_Group
     (A, Key    : Slots;
      Rank      : in out Slots;
      Following : in out Groups.Group_List;
      Used      : in out Natural)
   with
     Relaxed_Initialization => Following,
     Pre                    =>
       A'Length >= 2
       and then Key'First = A'First
       and then Key'Last = A'Last
       and then Rank'First = 1
       and then Rank'Last in A'Last .. BWT.Max_Length - 1
       and then (for all P of A => P in Rank'Range)
       and then Pairs.Distinct (A)
       and then Groups.Descending (Following, Used, Rank'Last)
       and then (Used = 0 or else A'Last < Following (Used).First),
     Post                   =>
       Groups.Descending (Following, Used, Rank'Last)
       and then Used >= Used'Old
       and then (for all G in 1 .. Used'Old =>
                   Following (G) = Following'Old (G))
       and then (Used = 0 or else Following (Used).First >= A'First)
       and then (for all G in Used'Old + 1 .. Used =>
                   Following (G).First in A'Range
                   and then Starts_Run (Key, Following (G).First)
                   and then Following (G).Last
                            = Run_End (Key, Following (G).First))
       and then (for all I in A'First .. A'Last - 1 =>
                   (if Key (I) = Key (I + 1)
                    then
                      (for some G in Used'Old + 1 .. Used =>
                         I in Following (G).First .. Following (G).Last - 1)))
       and then (for all I in A'Range => Rank (A (I)) = Run_End (Key, I))
       and then (for all R in Rank'Range =>
                   (if (for all P of A => P /= R)
                    then Rank (R) = Rank'Old (R)))
   is
      use type Groups.Group;
      Last  : Natural := A'Last;
      Prior : constant Natural := Used
      with Ghost;
   begin
      for I in reverse A'Range loop
         Rank (A (I)) := Last;
         if I = A'First or else Key (I - 1) /= Key (I) then
            if I < Last then
               Groups.Append (Following, Used, Rank'Last, I, Last);
            end if;
            Last := I - 1;
         end if;
         pragma
           Loop_Invariant
             (Last
                = (if I = A'First or else Key (I - 1) /= Key (I)
                   then I - 1
                   else Run_End (Key, I)));
         pragma
           Loop_Invariant
             (for all J in I .. A'Last => Rank (A (J)) = Run_End (Key, J));
         pragma
           Loop_Invariant
             (for all R in Rank'Range =>
                (if (for all P of A => P /= R)
                 then Rank (R) = Rank'Loop_Entry (R)));
         pragma
           Loop_Invariant
             (Groups.Descending (Following, Used, Rank'Last)
                and then Used >= Prior);
         pragma
           Loop_Invariant
             (for all G in 1 .. Prior =>
                Following (G) = Following'Loop_Entry (G));
         pragma
           Loop_Invariant (Used = 0 or else Last < Following (Used).First);
         pragma Loop_Invariant (Used = 0 or else Following (Used).First >= I);
         pragma
           Loop_Invariant
             (for all G in Prior + 1 .. Used =>
                Following (G).First in I .. A'Last
                and then Starts_Run (Key, Following (G).First)
                and then Following (G).Last
                         = Run_End (Key, Following (G).First));
         pragma
           Loop_Invariant
             (for all J in Last + 1 .. A'Last - 1 =>
                (if Key (J) = Key (J + 1)
                 then
                   (for some G in Prior + 1 .. Used =>
                      J in Following (G).First .. Following (G).Last - 1)));
      end loop;
   end Assign_Group;

   procedure Step
     (A, Rank   : in out Slots;
      Open      : in out Groups.Group_List;
      Count     : in out Natural;
      Span      : Positive;
      Key       : out Slots;
      Following : out Groups.Group_List)
   is
      M    : constant Positive := A'Length;
      Used : Natural;
   begin
      Read_Keys (A, Rank, Open, Count, Span, Key);
      Order_Groups (A, Rank, Open, Count, Span, Key);
      Used := 0;
      for G of Open (1 .. Count) loop
         Assign_Group
           (A (G.First .. G.Last),
            Key (G.First .. G.Last),
            Rank,
            Following,
            Used);
      end loop;
      Open (1 .. Used) := Following (1 .. Used);
      Count := Used;
   end Step;
end BWT_Induced.Suffixes.Fast.Rounds;
