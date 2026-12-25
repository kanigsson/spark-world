package body Spark_Re_Trees
  with SPARK_Mode
is

   function Single (C : Character) return Byte_Set is
      Set : Byte_Set := Empty_Bytes;
   begin
      Set (C) := True;
      return Set;
   end Single;

   function Find_One
     (Text : String; First, Limit : Natural; Byte : Character) return Natural
   is
      subtype Block is String (1 .. 16);
      type Flags is array (Block'Range) of Boolean;
      Empty : constant Flags := [others => False];
      K     : Natural := First;
   begin
      --  Independent comparisons let GNAT test a block at once.
      while K <= Limit - Block'Length loop
         pragma Loop_Variant (Increases => K);
         pragma Loop_Invariant (K in First .. Limit);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in First .. K - 1 =>
                   Text (Text'First + J) /= Byte));
         declare
            Start : constant Positive := Text'First + K;
            Part  : constant Block :=
              Text (Start .. Start + (Block'Length - 1));
            Hits  : constant Flags :=
              [for J in Block'Range => Part (J) = Byte];
         begin
            exit when Hits /= Empty;
            pragma
              Assert (Static => (for all J in Block'Range => not Hits (J)));
            pragma
              Assert
                (Static =>
                   (for all J in K .. K + (Block'Length - 1) =>
                      Hits ((J - K) + 1) = (Text (Text'First + J) = Byte)));
         end;
         K := K + Block'Length;
      end loop;
      for I in K .. Limit - 1 loop
         if Text (Text'First + I) = Byte then
            return I;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all J in First .. I => Text (Text'First + J) /= Byte));
      end loop;
      return Limit;
   end Find_One;

   procedure Lemma_Byte_Nodes (A, B : Tree; Prefix, Last : Node_Id) is
   begin
      if Prefix < Last then
         Lemma_Byte_Nodes (A, B, Prefix, Last - 1);
      elsif Last > 0 then
         Lemma_Byte_Nodes (A, B, Prefix - 1, Last - 1);
      end if;
   end Lemma_Byte_Nodes;

   procedure Lemma_Empty_Repetition
     (Nodes     : Tree;
      Id        : Live_Node;
      Text      : String;
      Position  : Natural;
      Low, High : Natural;
      Unlimited : Boolean) is
   begin
      if Low > 0 then
         Lemma_Empty_Repetition
           (Nodes,
            Id,
            Text,
            Position,
            Low - 1,
            (if Unlimited then High else High - 1),
            Unlimited);
      end if;
   end Lemma_Empty_Repetition;

   procedure Lemma_Nullable
     (Nodes : Tree; Id : Live_Node; Text : String; Position : Natural)
   is
      N : constant Node := Get (Nodes, Id);
   begin
      case N.Kind is
         when Concat_Node | Alt_Node =>
            Lemma_Nullable (Nodes, N.Left, Text, Position);
            Lemma_Nullable (Nodes, N.Right, Text, Position);

         when Repeat_Node            =>
            Lemma_Nullable (Nodes, N.Left, Text, Position);
            Lemma_Empty_Repetition
              (Nodes, Id, Text, Position, N.Low, N.High, N.Unlimited);

         when others                 =>
            null;
      end case;
   end Lemma_Nullable;

   procedure Repetition_Middle
     (Nodes                  : Tree;
      Id                     : Live_Node;
      Text                   : String;
      First, Last, Low, High : Natural;
      Unlimited              : Boolean;
      Middle                 : out Natural) is
   begin
      for M in First .. Last loop
         if (Low > 0 or not Unlimited or M > First)
           and then Matches (Nodes, Get (Nodes, Id).Left, Text, First, M)
           and then Repeated_Matches
                      (Nodes,
                       Id,
                       Text,
                       M,
                       Last,
                       (if Low > 0 then Low - 1 else 0),
                       (if Unlimited then High else High - 1),
                       Unlimited)
         then
            Middle := M;
            return;
         end if;
         pragma
           Loop_Invariant
             (for all K in First .. M =>
                not ((Low > 0 or not Unlimited or K > First)
                     and then Matches
                                (Nodes, Get (Nodes, Id).Left, Text, First, K)
                     and then Repeated_Matches
                                (Nodes,
                                 Id,
                                 Text,
                                 K,
                                 Last,
                                 (if Low > 0 then Low - 1 else 0),
                                 (if Unlimited then High else High - 1),
                                 Unlimited)));
      end loop;
      Middle := First;
      pragma Assert (False);
   end Repetition_Middle;

   function Reduced (Nodes : Tree; Id : Live_Node) return Node
   is (declare
         N : constant Node := Get (Nodes, Id);
       begin
         (if N.Kind = Repeat_Node
            and then (N.Unlimited or else N.High > 0)
            and then Get (Nodes, N.Left).Kind = Repeat_Node
            and then Get (Nodes, N.Left).Unlimited
          then
            (N
             with delta
               Low       =>
                 (if N.Low = 0 and then Get (Nodes, N.Left).Low = 0
                  then 1
                  else N.Low),
               High      => Natural'Max (1, N.Low),
               Unlimited => False)
          else N));

   --  Forget a minimum without inventing a nonempty iteration. A
   --  mandatory copy may have matched the empty span.
   procedure Forget_Minimum
     (Nodes : Tree; Id : Live_Node; Text : String; First, Last, Low : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then First <= Last
       and then Last <= Text'Length
       and then Low <= Max_Repetition
       and then Repeated_Matches
                  (Nodes,
                   Id,
                   Text,
                   First,
                   Last,
                   Low,
                   Get (Nodes, Id).High,
                   True),
     Post               =>
       Repeated_Matches
         (Nodes, Id, Text, First, Last, 0, Get (Nodes, Id).High, True),
     Subprogram_Variant => (Decreases => Low)
   is
      M : Natural;
   begin
      if Low > 0 then
         Repetition_Middle
           (Nodes, Id, Text, First, Last, Low, Get (Nodes, Id).High, True, M);
         Forget_Minimum (Nodes, Id, Text, M, Last, Low - 1);
      end if;
   end Forget_Minimum;

   --  Two consecutive matches of an unbounded repetition form one.
   --  Retain the minimum in the first and append the second as extras.
   procedure Append_Match
     (Nodes                 : Tree;
      Id                    : Live_Node;
      Text                  : String;
      First, Cut, Last, Low : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then Get (Nodes, Id).Unlimited
       and then First <= Cut
       and then Cut <= Last
       and then Last <= Text'Length
       and then Low <= Max_Repetition
       and then Repeated_Matches
                  (Nodes,
                   Id,
                   Text,
                   First,
                   Cut,
                   Low,
                   Get (Nodes, Id).High,
                   True)
       and then Matches (Nodes, Id, Text, Cut, Last),
     Post               =>
       Repeated_Matches
         (Nodes, Id, Text, First, Last, Low, Get (Nodes, Id).High, True),
     Subprogram_Variant => (Decreases => Low, Decreases => Cut - First)
   is
      N : constant Node := Get (Nodes, Id);
      M : Natural;
   begin
      if Low = 0 and then First = Cut then
         Forget_Minimum (Nodes, Id, Text, Cut, Last, N.Low);
      else
         Repetition_Middle (Nodes, Id, Text, First, Cut, Low, N.High, True, M);
         Append_Match
           (Nodes, Id, Text, M, Cut, Last, (if Low = 0 then 0 else Low - 1));
      end if;
   end Append_Match;

   function Can_Merge (Nodes : Tree; Id : Live_Node) return Boolean
   is (Get (Nodes, Id).Kind = Repeat_Node
       and then Get (Nodes, Get (Nodes, Id).Left).Kind = Repeat_Node
       and then Get (Nodes, Get (Nodes, Id).Left).Unlimited)
   with Ghost => Static, Pre => Tree_Valid (Nodes);

   --  The first copy of the outer repeat can absorb its whole tail.
   procedure Merge_Tail
     (Nodes                  : Tree;
      Id                     : Live_Node;
      Text                   : String;
      First, Cut, Last, High : Natural;
      Unlimited              : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Can_Merge (Nodes, Id)
       and then First <= Cut
       and then Cut <= Last
       and then Last <= Text'Length
       and then High <= Max_Repetition
       and then Matches (Nodes, Get (Nodes, Id).Left, Text, First, Cut)
       and then Repeated_Matches
                  (Nodes, Id, Text, Cut, Last, 0, High, Unlimited),
     Post               =>
       Matches (Nodes, Get (Nodes, Id).Left, Text, First, Last),
     Subprogram_Variant => (Decreases => High, Decreases => Last - Cut)
   is
      Child : constant Live_Node := Get (Nodes, Id).Left;
      M     : Natural;
   begin
      if Cut < Last then
         Repetition_Middle (Nodes, Id, Text, Cut, Last, 0, High, Unlimited, M);
         Append_Match
           (Nodes, Child, Text, First, Cut, M, Get (Nodes, Child).Low);
         Merge_Tail
           (Nodes,
            Id,
            Text,
            First,
            M,
            Last,
            (if Unlimited then High else High - 1),
            Unlimited);
      end if;
   end Merge_Tail;

   procedure One_Copy
     (Nodes                  : Tree;
      Id                     : Live_Node;
      Text                   : String;
      First, Last, Low, High : Natural;
      Unlimited              : Boolean)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Can_Merge (Nodes, Id)
       and then First <= Last
       and then Last <= Text'Length
       and then Low <= 1
       and then High <= Max_Repetition
       and then (Unlimited or High > 0),
     Post  =>
       Repeated_Matches (Nodes, Id, Text, First, Last, Low, High, Unlimited)
       = ((Low = 0 and First = Last)
          or Matches (Nodes, Get (Nodes, Id).Left, Text, First, Last))
   is
      M : Natural;
   begin
      if (Low /= 0 or First < Last)
        and then Repeated_Matches
                   (Nodes, Id, Text, First, Last, Low, High, Unlimited)
      then
         Repetition_Middle
           (Nodes, Id, Text, First, Last, Low, High, Unlimited, M);
         Merge_Tail
           (Nodes,
            Id,
            Text,
            First,
            M,
            Last,
            (if Unlimited then High else High - 1),
            Unlimited);
      end if;
   end One_Copy;

   --  A positive minimum is met by retaining all mandatory copies and
   --  merging the optional ones into the last. For a zero minimum one
   --  optional copy suffices. If the body always accepts empty, the
   --  remaining copy can itself be mandatory.
   procedure Least_Copies
     (Nodes                  : Tree;
      Id                     : Live_Node;
      Text                   : String;
      First, Last, Low, High : Natural;
      Unlimited              : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Can_Merge (Nodes, Id)
       and then First <= Last
       and then Last <= Text'Length
       and then Low <= Max_Repetition
       and then High <= Max_Repetition
       and then (Unlimited or (High > 0 and Low <= High)),
     Post               =>
       Repeated_Matches (Nodes, Id, Text, First, Last, Low, High, Unlimited)
       = Repeated_Matches
           (Nodes,
            Id,
            Text,
            First,
            Last,
            (if Low = 0 and then Get (Nodes, Get (Nodes, Id).Left).Low = 0
             then 1
             else Low),
            Natural'Max (1, Low),
            False),
     Subprogram_Variant => (Decreases => Low)
   is
      M     : Natural;
      Child : constant Live_Node := Get (Nodes, Id).Left;
   begin
      if Low <= 1 then
         One_Copy (Nodes, Id, Text, First, Last, Low, High, Unlimited);
         One_Copy
           (Nodes,
            Id,
            Text,
            First,
            Last,
            (if Get (Nodes, Child).Low = 0 then 1 else Low),
            1,
            False);
      elsif Repeated_Matches
              (Nodes, Id, Text, First, Last, Low, High, Unlimited)
        /= Repeated_Matches (Nodes, Id, Text, First, Last, Low, Low, False)
      then
         if Repeated_Matches
              (Nodes, Id, Text, First, Last, Low, High, Unlimited)
         then
            Repetition_Middle
              (Nodes, Id, Text, First, Last, Low, High, Unlimited, M);
         else
            Repetition_Middle
              (Nodes, Id, Text, First, Last, Low, Low, False, M);
         end if;
         Least_Copies
           (Nodes,
            Id,
            Text,
            M,
            Last,
            Low - 1,
            (if Unlimited then High else High - 1),
            Unlimited);
      end if;
   end Least_Copies;

   procedure Lemma_Reduced
     (Nodes : Tree; Id : Live_Node; Text : String; First, Last : Natural)
   is
      N : constant Node := Get (Nodes, Id);
   begin
      if Can_Merge (Nodes, Id) and then (N.Unlimited or else N.High > 0) then
         Least_Copies
           (Nodes, Id, Text, First, Last, N.Low, N.High, N.Unlimited);
      end if;
   end Lemma_Reduced;

end Spark_Re_Trees;
