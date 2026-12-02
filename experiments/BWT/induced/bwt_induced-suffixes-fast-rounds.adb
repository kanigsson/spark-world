package body BWT_Induced.Suffixes.Fast.Rounds
  with SPARK_Mode
is
   use type Groups.Group;
   use type Codes.Code;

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
            Codes.Compare_Keys (Before, I, J, Width);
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

   procedure Reordered_Class (Before, After, Rank : Slots; Lo, Hi : Positive)
   with
     Ghost,
     Pre  =>
       Classes (Before, Rank)
       and then Lo in Before'Range
       and then Hi in Lo .. Before'Last
       and then Rank (Before (Lo)) = Hi
       and then (Lo = 1 or else Rank (Before (Lo - 1)) = Lo - 1)
       and then After'First = 1
       and then After'Last = Before'Last
       and then Pairs.Distinct (After (Lo .. Hi))
       and then (for all I in After'Range =>
                   (if I in Lo .. Hi
                    then After (I) in Rank'Range and then Rank (After (I)) = Hi
                    else After (I) = Before (I))),
     Post =>
       Permutation (After)
       and then (for all I in After'Range =>
                   Rank (After (I)) = Rank (Before (I)))
   is
   begin
      pragma
        Assert
          (for all I in Before'Range =>
             ((I in Lo .. Hi) = (Rank (Before (I)) = Hi)));
      pragma
        Assert
          (for all I in After'Range =>
             After (I) in Rank'Range
             and then ((I in Lo .. Hi) = (Rank (After (I)) = Hi)));
      for I in After'Range loop
         for J in I + 1 .. After'Last loop
            if (I in Lo .. Hi) /= (J in Lo .. Hi) then
               pragma Assert (Rank (After (I)) /= Rank (After (J)));
            end if;
            pragma
              Loop_Invariant
                (for all Q in I + 1 .. J => After (I) /= After (Q));
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P + 1 .. After'Last => After (P) /= After (Q)));
      end loop;
   end Reordered_Class;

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
            pragma Assert (Group_Ordered (Key, Open (G)));
            Reordered_Class (Before, A, Rank, Lo, Hi);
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
                  else
                     pragma Assert (Open (H) = Open (G));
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
   with
     Ghost,
     Pre      => I in Key'Range,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Record_Group (Owner : in out Slots; First, Last, G : Positive)
   with
     Ghost,
     Pre  => First in Owner'Range and then Last in First .. Owner'Last,
     Post =>
       (for all J in Owner'Range =>
          Owner (J) = (if J in First .. Last then G else Owner'Old (J)))
   is
   begin
      Owner (First .. Last) := [others => G];
   end Record_Group;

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
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Starts_Run);
      Owner : Slots (A'Range) := [others => 0]
      with Ghost;
      Last  : Natural := A'Last;
      Prior : constant Natural := Used
      with Ghost;
   begin
      for I in reverse A'Range loop
         Rank (A (I)) := Last;
         if I = A'First or else Key (I - 1) /= Key (I) then
            if I < Last then
               pragma Assert (Starts_Run (Key, I));
               Groups.Append (Following, Used, Rank'Last, I, Last);
               Record_Group (Owner, I, Last - 1, Used);
               pragma Assert (Starts_Run (Key, Following (Used).First));
               pragma
                 Assert
                   (for all G in Prior + 1 .. Used =>
                      Starts_Run (Key, Following (G).First));
               pragma
                 Assert
                   (for all J in I .. Last - 1 =>
                      J
                      in Following (Used).First .. Following (Used).Last - 1);
               pragma
                 Assert
                   (for all J in I .. Last - 1 =>
                      (for some G in Prior + 1 .. Used =>
                         J in Following (G).First .. Following (G).Last - 1));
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
                Following (G).First in I .. A'Last);
         pragma
           Loop_Invariant
             (for all G in Prior + 1 .. Used =>
                Starts_Run (Key, Following (G).First));
         pragma
           Loop_Invariant
             (for all G in Prior + 1 .. Used =>
                Following (G).Last = Run_End (Key, Following (G).First));
         pragma
           Loop_Invariant
             (if Last in A'First .. A'Last - 1
                then Key (Last) /= Key (Last + 1));
         pragma
           Loop_Invariant
             (for all J in Last + 1 .. A'Last - 1 =>
                (if Key (J) = Key (J + 1)
                 then
                   Owner (J) in Prior + 1 .. Used
                   and then J
                            in Following (Owner (J)).First
                             .. Following (Owner (J)).Last - 1));
      end loop;
   end Assign_Group;

   function Listed_Runs
     (S : Codes.Sequence; Work : Groups.Group_List; Used : Natural)
      return Boolean
   is (S'First = 1
       and then S'Last in 1 .. BWT.Max_Length / 2
       and then Groups.Descending (Work, Used, S'Last)
       and then (for all G in 1 .. Used =>
                   Codes.Starts (S, Work (G).First)
                   and then Work (G).Last = Codes.Run_End (S, Work (G).First))
       and then (for all I in 1 .. S'Last - 1 =>
                   (if S (I) = S (I + 1)
                    then
                      (for some G in 1 .. Used =>
                         I in Work (G).First .. Work (G).Last - 1))))
   with Ghost, Relaxed_Initialization => Work;

   procedure Refined_Order
     (Base, Rank : Slots; Inv : Positions; S : Codes.Sequence; Span : Positive)
   with
     Ghost,
     Pre  =>
       Codes.Valid (Base)
       and then Codes.Valid (Rank)
       and then Rank'Last = Base'Last
       and then Inv'First = 1
       and then Inv'Last = Rank'Last
       and then S'First = 1
       and then S'Last = Rank'Last
       and then Codes.Ascending (S)
       and then (for all R in Rank'Range =>
                   Inv (R) in S'Range
                   and then Rank (R) = Codes.Run_End (S, Inv (R))
                   and then S (Inv (R)) = Codes.Value (Base, R, Span)),
     Post => Improves (Base, Rank, Span)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Codes.Value);
      pragma
        Annotate
          (GNATprove,
           Hide_Info,
           "Expression_Function_Body",
           Prefixes.Numeric_Order);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Codes.Order_Of);
      procedure One (I : Positive)
      with
        Pre  =>
          I in Rank'Range
          and then Codes.Valid (Base)
          and then Codes.Valid (Rank)
          and then Rank'Last = Base'Last
          and then Inv'First = 1
          and then Inv'Last = Rank'Last
          and then S'First = 1
          and then S'Last = Rank'Last
          and then Codes.Ascending (S)
          and then (for all R in Rank'Range =>
                      Inv (R) in S'Range
                      and then Rank (R) = Codes.Run_End (S, Inv (R))
                      and then S (Inv (R)) = Codes.Value (Base, R, Span)),
        Post =>
          (for all J in Rank'Range =>
             Prefixes.Numeric_Order (Rank (I), Rank (J))
             = Codes.Order_Of
                 (Codes.Value (Base, I, Span), Codes.Value (Base, J, Span)))
      is
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Codes.Value);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Prefixes.Numeric_Order);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Codes.Order_Of);
      begin
         for J in Rank'Range loop
            Codes.Relate (S, Inv (I), Inv (J));
            pragma
              Loop_Invariant
                (for all Q in 1 .. J =>
                   Prefixes.Numeric_Order (Rank (I), Rank (Q))
                   = Codes.Order_Of
                       (Codes.Value (Base, I, Span),
                        Codes.Value (Base, Q, Span)));
         end loop;
      end One;
   begin
      for I in Rank'Range loop
         One (I);
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in Rank'Range =>
                   Prefixes.Numeric_Order (Rank (P), Rank (Q))
                   = Codes.Order_Of
                       (Codes.Value (Base, P, Span),
                        Codes.Value (Base, Q, Span))));
      end loop;
   end Refined_Order;

   procedure Refined_Classes (A, Rank : Slots; S : Codes.Sequence)
   with
     Ghost,
     Pre  =>
       Permutation (A)
       and then Codes.Valid (Rank)
       and then Rank'Last = A'Last
       and then S'First = 1
       and then S'Last = A'Last
       and then Codes.Ascending (S)
       and then (for all I in A'Range => Rank (A (I)) = Codes.Run_End (S, I)),
     Post => Classes (A, Rank)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Codes.Run_End);
   begin
      for I in A'Range loop
         for J in I .. A'Last loop
            Codes.Relate (S, I, J);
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
   end Refined_Classes;

   procedure Rank_Result
     (A, Base, Rank : Slots;
      S             : Codes.Sequence;
      Work          : Groups.Group_List;
      Used          : Natural;
      Span          : Positive)
   with
     Ghost,
     Relaxed_Initialization => Work,
     Pre                    =>
       Permutation (A)
       and then Codes.Valid (Base)
       and then Base'Last = A'Last
       and then Rank'First = 1
       and then Rank'Last = A'Last
       and then S'First = 1
       and then S'Last = A'Last
       and then Codes.Ascending (S)
       and then Listed_Runs (S, Work, Used)
       and then (for all I in A'Range =>
                   S (I) = Codes.Value (Base, A (I), Span)
                   and then Rank (A (I)) = Codes.Run_End (S, I)),
     Post                   =>
       Active (A, Rank, Work, Used) and then Improves (Base, Rank, Span)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Improves);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Codes.Value);
      pragma
        Annotate
          (GNATprove,
           Hide_Info,
           "Expression_Function_Body",
           Prefixes.Numeric_Order);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Codes.Order_Of);
      Inv : constant Positions := Codes.Inverse (A);
   begin
      pragma
        Assert
          (for all R in A'Range =>
             Rank (R) = Codes.Run_End (S, Inv (R))
             and then S (Inv (R)) = Codes.Value (Base, R, Span));
      pragma Assert (for all R of Rank => R in A'Range);
      Refined_Classes (A, Rank, S);
      pragma Assert (Classes (A, Rank));
      pragma Assert (Active (A, Rank, Work, Used));
      Refined_Order (Base, Rank, Inv, S, Span);
   end Rank_Result;

   function Mapped
     (Open : Groups.Group_List; Count : Natural; Map : Slots) return Boolean
   is (Map'First = 1
       and then Map'Last in 1 .. BWT.Max_Length / 2
       and then Groups.Descending (Open, Count, Map'Last)
       and then (for all I in Map'Range =>
                   Map (I) in 0 .. Count
                   and then (if Map (I) > 0
                             then
                               I
                               in Open (Map (I)).First .. Open (Map (I)).Last))
       and then (for all G in 1 .. Count =>
                   (for all I in Open (G).First .. Open (G).Last =>
                      Map (I) = G)))
   with Ghost, Relaxed_Initialization => Open;

   procedure Ordered_Codes
     (A, Base, Key, Map : Slots;
      Open              : Groups.Group_List;
      Count             : Natural;
      S                 : Codes.Sequence;
      Span              : Positive)
   with
     Ghost,
     Relaxed_Initialization => (Open, Key),
     Pre                    =>
       Keyed (A, Base, Key, Open, Count, Span)
       and then Mapped (Open, Count, Map)
       and then Map'Last = A'Last
       and then (for all G in 1 .. Count => Group_Ordered (Key, Open (G)))
       and then S'First = 1
       and then S'Last = A'Last
       and then (for all I in A'Range =>
                   S (I) = Codes.Value (Base, A (I), Span)),
     Post                   =>
       Codes.Ascending (S)
       and then (for all I in A'Range =>
                   (if Map (I) = 0
                    then Base (A (I)) = I and then Codes.Run_End (S, I) = I))
       and then (for all I in 1 .. A'Last - 1 =>
                   (if S (I) = S (I + 1)
                    then Map (I) > 0 and then Map (I) = Map (I + 1)))
       and then (for all G in 1 .. Count =>
                   Codes.Starts (S, Open (G).First)
                   and then Codes.Run_End (S, Open (G).Last) = Open (G).Last)
   is
      procedure Pair_Order (I, J : Positive)
      with
        Pre  =>
          Keyed (A, Base, Key, Open, Count, Span)
          and then Mapped (Open, Count, Map)
          and then Map'Last = A'Last
          and then I in A'Range
          and then J in I .. A'Last
          and then (for all G in 1 .. Count => Group_Ordered (Key, Open (G))),
        Post =>
          Codes.Value (Base, A (I), Span) <= Codes.Value (Base, A (J), Span)
      is
      begin
         if I < J and then Base (A (I)) = Base (A (J)) then
            pragma Assert (I < Base (A (I)));
            pragma Assert (Map (I) > 0);
            declare
               G : constant Positive := Map (I);
            begin
               pragma Assert (I in Open (G).First .. Open (G).Last);
               pragma Assert (Base (A (I)) = Open (G).Last);
               pragma Assert (J in Open (G).First .. Open (G).Last);
               pragma Assert (Key (I) <= Key (J));
            end;
         end if;
         Codes.Compare_Keys (Base, A (I), A (J), Span);
      end Pair_Order;
   begin
      for I in A'Range loop
         for J in I .. A'Last loop
            Pair_Order (I, J);
            pragma Loop_Invariant (for all Q in I .. J => S (I) <= S (Q));
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P .. A'Last => S (P) <= S (Q)));
      end loop;
      for I in A'Range loop
         if I < A'Last then
            Codes.Compare_Keys (Base, A (I), A (I + 1), Span);
            pragma
              Assert
                (if Base (A (I)) = Base (A (I + 1))
                   then Map (I) > 0 and then Map (I) = Map (I + 1));
         end if;

         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (if Map (P) = 0
                 then Base (A (P)) = P and then Codes.Run_End (S, P) = P));
         pragma
           Loop_Invariant
             (for all P in 1 .. Integer'Min (I, A'Last - 1) =>
                (if S (P) = S (P + 1)
                 then Map (P) > 0 and then Map (P) = Map (P + 1)));
      end loop;
      for G in 1 .. Count loop
         declare
            Lo : constant Positive := Open (G).First;
            Hi : constant Positive := Open (G).Last;
         begin
            if Lo > 1 then
               Codes.Compare_Keys (Base, A (Lo - 1), A (Lo), Span);
            end if;
            if Hi < A'Last then
               Codes.Compare_Keys (Base, A (Hi), A (Hi + 1), Span);
            end if;
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. G =>
                Codes.Starts (S, Open (H).First)
                and then Codes.Run_End (S, Open (H).Last) = Open (H).Last);
      end loop;
   end Ordered_Codes;

   procedure Transfer_Run
     (S : Codes.Sequence; Key : Slots; Class, I : Positive)
   with
     Ghost,
     Pre                =>
       S'First = 1
       and then S'Last < BWT.Max_Length
       and then Class <= BWT.Max_Length
       and then Key'First >= S'First
       and then Key'Last <= S'Last
       and then I in Key'Range
       and then Codes.Starts (S, Key'First)
       and then Codes.Run_End (S, Key'Last) = Key'Last
       and then (for all J in Key'Range =>
                   Key (J) in 0 .. BWT.Max_Length
                   and then S (J) = Codes.Join (Class, Key (J))),
     Post               =>
       Run_End (Key, I) = Codes.Run_End (S, I)
       and then Starts_Run (Key, I) = Codes.Starts (S, I),
     Subprogram_Variant => (Decreases => Key'Last - I)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Starts_Run);
   begin
      if I < Key'Last and then Key (I) = Key (I + 1) then
         Transfer_Run (S, Key, Class, I + 1);
      end if;
   end Transfer_Run;

   procedure Transfer_All (S : Codes.Sequence; Key : Slots; Class : Positive)
   with
     Ghost,
     Pre  =>
       S'First = 1
       and then S'Last < BWT.Max_Length
       and then Class <= BWT.Max_Length
       and then Key'First in S'Range
       and then Key'Last in Key'First .. S'Last
       and then Codes.Starts (S, Key'First)
       and then Codes.Run_End (S, Key'Last) = Key'Last
       and then (for all J in Key'Range =>
                   Key (J) in 0 .. BWT.Max_Length
                   and then S (J) = Codes.Join (Class, Key (J))),
     Post =>
       (for all I in Key'Range => Run_End (Key, I) = Codes.Run_End (S, I))
       and then (for all I in Key'Range =>
                   Starts_Run (Key, I) = Codes.Starts (S, I))
   is
   begin
      for I in Key'Range loop
         Transfer_Run (S, Key, Class, I);
         pragma
           Loop_Invariant
             (for all J in Key'First .. I =>
                Run_End (Key, J) = Codes.Run_End (S, J));
         pragma
           Loop_Invariant
             (for all J in Key'First .. I =>
                Starts_Run (Key, J) = Codes.Starts (S, J));
      end loop;
   end Transfer_All;

   function Covered
     (Work : Groups.Group_List; Used, N, Row : Natural) return Boolean
   is (for some G in 1 .. Used => Row in Work (G).First .. Work (G).Last - 1)
   with
     Ghost,
     Relaxed_Initialization => Work,
     Pre                    => Groups.Descending (Work, Used, N);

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
      declare
         Base : constant Slots := Rank
         with Ghost;
         S    : constant Codes.Sequence := Codes.Keys (A, Base, Span)
         with Ghost;
         Map  : constant Slots := Groups.Owners (Open, Count, M)
         with Ghost;
      begin
         Ordered_Codes (A, Base, Key, Map, Open, Count, S, Span);
         Groups.Disjoint (Open, Count, M);
         Used := 0;
         for G in 1 .. Count + 1 loop
            pragma Loop_Invariant (Groups.Descending (Following, Used, M));
            pragma
              Loop_Invariant
                (Used = 0
                   or else G > Count
                   or else Open (G).Last < Following (Used).First);
            pragma
              Loop_Invariant
                (for all H in 1 .. Used =>
                   Codes.Starts (S, Following (H).First)
                   and then Following (H).Last
                            = Codes.Run_End (S, Following (H).First));
            pragma
              Loop_Invariant
                (for all I in 1 .. M - 1 =>
                   (if S (I) = S (I + 1) and then Map (I) < G
                    then Covered (Following, Used, M, I)));
            pragma
              Loop_Invariant
                (for all I in A'Range =>
                   Rank (A (I))
                   = (if Map (I) < G
                      then Codes.Run_End (S, I)
                      else Base (A (I))));
            exit when G > Count;
            declare
               Lo    : constant Positive := Open (G).First;
               Hi    : constant Positive := Open (G).Last;
               Saved : constant Slots := Rank
               with Ghost;
               Prior : constant Natural := Used
               with Ghost;
            begin
               pragma Assert (for all J in Lo .. Hi => Base (A (J)) = Hi);
               pragma
                 Assert
                   (for all J in Lo .. Hi =>
                      Key (J) in 0 .. BWT.Max_Length
                      and then S (J) = Codes.Join (Hi, Key (J)));
               Transfer_All (S, Key (Lo .. Hi), Hi);
               pragma
                 Assert
                   (for all J in A'Range =>
                      (if J not in Lo .. Hi
                       then (for all V of A (Lo .. Hi) => V /= A (J))));
               Assign_Group
                 (A (Lo .. Hi), Key (Lo .. Hi), Rank, Following, Used);
               pragma
                 Assert
                   (for all J in A'Range =>
                      (if J not in Lo .. Hi
                       then Rank (A (J)) = Saved (A (J))));
               pragma
                 Assert
                   (for all J in Lo .. Hi =>
                      Rank (A (J)) = Codes.Run_End (S, J));
               pragma
                 Assert
                   (for all J in A'Range => ((J in Lo .. Hi) = (Map (J) = G)));
               pragma
                 Assert
                   (for all H in Prior + 1 .. Used =>
                      Codes.Starts (S, Following (H).First)
                      and then Following (H).Last
                               = Codes.Run_End (S, Following (H).First));
               pragma
                 Assert
                   (for all J in Lo .. Hi - 1 =>
                      (if S (J) = S (J + 1)
                       then
                         Key (J) = Key (J + 1)
                         and then Covered (Following, Used, M, J)));
               pragma
                 Assert
                   (for all J in A'Range =>
                      (if J not in Lo .. Hi
                       then (for all V of A (Lo .. Hi) => V /= A (J))));
            end;
         end loop;
         pragma
           Assert
             (for all I in 1 .. M - 1 =>
                (if S (I) = S (I + 1) then Covered (Following, Used, M, I)));
         pragma Assert (Listed_Runs (S, Following, Used));
         Rank_Result (A, Base, Rank, S, Following, Used, Span);
         Open (1 .. Used) := Following (1 .. Used);
         Count := Used;
      end;
   end Step;
end BWT_Induced.Suffixes.Fast.Rounds;
