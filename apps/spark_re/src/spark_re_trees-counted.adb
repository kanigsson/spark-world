package body Spark_Re_Trees.Counted
  with SPARK_Mode
is

   --  With a finite bound, a later delimiter cannot rescue the
   --  match. Stop as soon as the prefix would be too long.
   function Scan_Limit (Guard : Limits; Text : String) return Natural
   is (if Guard.High = 0 or else Guard.Period /= 0
       then Text'Length
       else Natural'Min (Text'Length, Guard.High + 1));

   function Boundary (Guard : Limits; Text : String) return Natural
   with
     Pre  => Guard.Marker /= 0,
     Post =>
       (Static =>
          Boundary'Result <= Scan_Limit (Guard, Text)
          and then (if Boundary'Result < Scan_Limit (Guard, Text)
                    then
                      Character'Pos (Text (Text'First + Boundary'Result)) + 1
                      = Guard.Marker)
          and then (for all I in 0 .. Boundary'Result - 1 =>
                      Character'Pos (Text (Text'First + I)) + 1
                      /= Guard.Marker))
   is
      Delimiter : constant Character := Character'Val (Guard.Marker - 1);
      Limit     : constant Natural := Scan_Limit (Guard, Text);
   begin
      return Find_One (Text, 0, Limit, Delimiter);
   end Boundary;

   function Allows (Guard : Limits; Text : String) return Boolean
   is (Allows
         (Guard,
          (if Guard.Marker = 0 then Text'Length else Boundary (Guard, Text))));

   function Allows
     (Guard : Limits; Text : String; Whole : Boolean) return Boolean
   is ((Guard.Whole_Only and then not Whole) or else Allows (Guard, Text));

   procedure Lemma_Boundary (Guard : Limits; Text : String; Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Last < Text'Length
       and then Character'Pos (Text (Text'First + Last)) + 1 = Guard.Marker
       and then (for all I in 0 .. Last - 1 =>
                   Text (Text'First + I) /= Text (Text'First + Last)),
     Post  => Allows (Guard, Text) = Allows (Guard, Last)
   is
      Found : constant Natural := Boundary (Guard, Text);
   begin
      pragma Assert (Found = Natural'Min (Last, Scan_Limit (Guard, Text)));
   end Lemma_Boundary;

   --  Inspect a left-associated concatenation beginning with ^. A
   --  nonzero Target identifies the single variable-width component.
   --  Keep Prefix and Form small. The compiler passes them up the
   --  recursive calls to Inspect and Describe. Inlining those functions
   --  can duplicate a level of the recursion and its temporaries.
   subtype Width is Natural range 0 .. Max_Pattern_Length;
   type Prefix is record
      Fits   : Boolean := False;
      Fixed  : Width := 0;
      Target : Node_Id := 0;
   end record
   with Pack, Alignment => 4;
   None : constant Prefix := (others => <>);

   --  For a word of length D over a single byte set, each iteration
   --  adds D bytes. For a choice that includes the one-byte case, D
   --  is 1 and additional, longer words can be redundant under star.
   subtype Unit_Size is Natural range 0 .. Max_Repetition;
   type Form is record
      Unit  : Live_Node;
      Size  : Unit_Size;
      Exact : Boolean;
   end record
   with Pack, Alignment => 4;
   No_Form : constant Form := (1, 0, False);

   --  Keep the temporary byte sets out of recursive calls to Describe.
   function Merge (Nodes : Tree; Kind : Node_Kind; X, Y : Form) return Form
   is (if X.Size = 0
         or else Y.Size = 0
         or else Alphabet (Nodes, Get (Nodes, X.Unit))
                 /= Alphabet (Nodes, Get (Nodes, Y.Unit))
       then No_Form
       elsif Kind = Concat_Node
       then
         (if X.Exact
            and then Y.Exact
            and then X.Size + Y.Size <= Max_Repetition
          then (X.Unit, X.Size + Y.Size, True)
          else No_Form)
       elsif X.Size = Y.Size
       then (X.Unit, X.Size, X.Exact and Y.Exact)
       elsif X.Size = 1 or else Y.Size = 1
       then (X.Unit, 1, False)
       else No_Form)
   with No_Inline;

   function Describe (Nodes : Tree; Id : Live_Node) return Form
   is (case Kind_Of (Nodes, Id) is
         when Bytes_Node             => (Id, 1, True),
         when Concat_Node | Alt_Node =>
           Merge
             (Nodes,
              Kind_Of (Nodes, Id),
              Describe (Nodes, Nodes.Data (Id).Left),
              Describe (Nodes, Nodes.Data (Id).Right)),
         when others                 => No_Form)
   with No_Inline, Global => null, Subprogram_Variant => (Decreases => Id);
   pragma Precondition (Static => Tree_Valid (Nodes));
   pragma
     Postcondition
       (Static =>
          (if Describe'Result.Size /= 0
           then
             Describe'Result.Unit <= Id
             and then Get (Nodes, Describe'Result.Unit).Kind = Bytes_Node
             and then (Describe'Result.Exact
                       or else Describe'Result.Size = 1)));

   --  For a finite bound we keep the entire body. The length
   --  determines the number of copies even when the bytes differ.
   --  Zero means we did not find a fixed, positive width that fits.
   function Word_Size (Nodes : Tree; Id : Live_Node) return Unit_Size
   is (declare
         Kind : constant Node_Kind := Kind_Of (Nodes, Id);
       begin
         (if Kind = Bytes_Node
          then 1
          elsif Kind not in Concat_Node | Alt_Node
          then 0
          else
            (declare
               X : constant Unit_Size :=
                 Word_Size (Nodes, Nodes.Data (Id).Left);
               Y : constant Unit_Size :=
                 Word_Size (Nodes, Nodes.Data (Id).Right);
             begin
               (if Kind = Alt_Node
                then (if X = Y then X else 0)
                elsif X > 0 and then Y > 0 and then X + Y <= Unit_Size'Last
                then X + Y
                else 0))))
   with No_Inline, Global => null, Subprogram_Variant => (Decreases => Id);
   pragma Precondition (Static => Tree_Valid (Nodes));

   function Repetition (Nodes : Tree; N : Node) return Form
   is (if N.Left = 0
       then No_Form
       elsif N.Unlimited
       then Describe (Nodes, N.Left)
       else (N.Left, Word_Size (Nodes, N.Left), True))
   with Pre => (Static => Tree_Valid (Nodes));

   procedure Lemma_Form_Frame (A, B : Tree; Id : Live_Node)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Same_Classes (A, B)
       and then (for all J in Live_Node => Get (A, J) = Get (B, J)),
     Post               =>
       Describe (A, Id) = Describe (B, Id)
       and then Word_Size (A, Id) = Word_Size (B, Id)
   is
      N : constant Node := Get (A, Id);
   begin
      pragma Assert (Get (A, Id) = Get (B, Id));
      pragma Assert (Kind_Of (A, Id) = Kind_Of (B, Id));
      if N.Kind in Concat_Node | Alt_Node then
         pragma Assert (A.Data (Id) = B.Data (Id));
         Lemma_Form_Frame (A, B, N.Left);
         Lemma_Form_Frame (A, B, N.Right);
         declare
            L : constant Form := Describe (A, N.Left);
            R : constant Form := Describe (A, N.Right);
         begin
            pragma Assert (Same_Node (A, B, L.Unit));
            pragma Assert (Same_Node (A, B, R.Unit));
            pragma Assert (Merge (A, N.Kind, L, R) = Merge (B, N.Kind, L, R));
         end;
      end if;
   end Lemma_Form_Frame;

   function Uniform
     (Set : Byte_Set; Text : String; First, Last : Natural) return Boolean
   is (for all J in First .. Last - 1 => Set (Text (Text'First + J)))
   with Ghost => Static, Pre => First <= Last and then Last <= Text'Length;

   --  Any match uses only bytes in Set. Conversely every word of the
   --  reported size over Set is accepted. For an exact form the size
   --  is also necessary.
   function Describes
     (P           : Form;
      Set         : Byte_Set;
      Text        : String;
      First, Last : Natural;
      Accepted    : Boolean) return Boolean
   is ((if Accepted
        then
          Uniform (Set, Text, First, Last)
          and then (if P.Exact then Last - First = P.Size))
       and then (if Last - First = P.Size
                   and then Uniform (Set, Text, First, Last)
                 then Accepted))
   with Ghost => Static, Pre => First <= Last and then Last <= Text'Length;

   --  A finite repetition with upper bound zero or one already
   --  takes at most as many states as a loop. Only fold a star when
   --  a compound body can be reduced to one byte.
   function Can_Fold (Nodes : Tree; Id : Live_Node) return Boolean
   is (declare
         N : constant Node := Get (Nodes, Id);
       begin
         N.Kind = Repeat_Node
         and then N.Left /= 0
         and then (if N.Unlimited
                   then
                     N.Low = 0
                     and then Get (Nodes, N.Left).Kind
                              in Alt_Node | Concat_Node
                     and then Describe (Nodes, N.Left).Size > 0
                   else N.High > 1 and then Word_Size (Nodes, N.Left) /= 0))
   with Pre => (Static => Tree_Valid (Nodes));

   function Guard_For (N : Node; F : Form; Fixed : Width) return Limits
   is (if N.Unlimited
       then (Fixed, 0, F.Size, 0, False)
       else (Fixed + N.Low * F.Size, Fixed + N.High * F.Size, 0, 0, False));

   function Extend (Nodes : Tree; Id : Live_Node; P : Prefix) return Prefix
   is (if not P.Fits
       then None
       elsif Get (Nodes, Id).Kind = Bytes_Node and then P.Fixed < Width'Last
       then (True, P.Fixed + 1, P.Target)
       elsif P.Target = 0 and then Can_Fold (Nodes, Id)
       then (True, P.Fixed, Id)
       else None)
   with No_Inline, Pre => (Static => Tree_Valid (Nodes));

   function Inspect (Nodes : Tree; Id : Live_Node) return Prefix
   is (case Kind_Of (Nodes, Id) is
         when Start_Node  => (True, 0, 0),
         when Concat_Node =>
           Extend
             (Nodes,
              Nodes.Data (Id).Right,
              Inspect (Nodes, Nodes.Data (Id).Left)),
         when others      => None)
   with No_Inline, Global => null, Subprogram_Variant => (Decreases => Id);
   pragma Precondition (Static => Tree_Valid (Nodes));
   pragma
     Postcondition
       (Static =>
          (if Inspect'Result.Target /= 0
           then
             Inspect'Result.Fits
             and then Inspect'Result.Target <= Nodes.Capacity
             and then Can_Fold (Nodes, Inspect'Result.Target)));

   --  A mandatory final literal fixes the endpoint too, provided
   --  no earlier byte test could consume it. The criterion includes
   --  all earlier nodes, even ones not reached by the prefix.
   function Excludes
     (Nodes : Tree; Id : Live_Node; C : Character) return Boolean
   is (for all K in 1 .. Id =>
         (if Get (Nodes, K).Kind = Bytes_Node
          then
            (if Get (Nodes, K).Is_Class
             then not Class_Bytes (Nodes, Get (Nodes, K)) (C)
             else Get (Nodes, K).Literal /= C)));

   function Stop_At (N : Node) return Natural
   is (if N.Kind = End_Node then 0 else Character'Pos (N.Literal) + 1);

   function Select_Run (Nodes : Tree; Root : Live_Node) return Prefix
   is (declare
         N : constant Node := Get (Nodes, Root);
       begin
         (if N.Kind = Concat_Node
            and then (Get (Nodes, N.Right).Kind = End_Node
                      or else (Get (Nodes, N.Right).Kind = Bytes_Node
                               and then not Get (Nodes, N.Right).Is_Class
                               and then Get (Nodes, 1).Kind = Start_Node
                               and then Excludes
                                          (Nodes,
                                           N.Left,
                                           Get (Nodes, N.Right).Literal)))
          then Inspect (Nodes, N.Left)
          else None))
   with Global => null;
   pragma Precondition (Static => Tree_Valid (Nodes));
   pragma
     Postcondition
       (Static =>
          (if Select_Run'Result.Target /= 0
           then
             Select_Run'Result.Fits
             and then Select_Run'Result.Target <= Nodes.Capacity
             and then Can_Fold (Nodes, Select_Run'Result.Target)));

   --  With no leading anchor, a zero-minimum finite repeat
   --  followed only by byte tests and end assertions can use a
   --  star. In search mode we can always start after the repeat.
   function With_Suffix (P : Prefix; Extra : Width) return Prefix
   is (if P.Target = 0 or else Extra > Width'Last - P.Fixed
       then None
       else (True, P.Fixed + Extra, P.Target))
   with Ghost => Static;

   function Leading (Nodes : Tree; Id : Live_Node) return Prefix
   is (declare
         N : constant Node := Get (Nodes, Id);
       begin
         (if N.Kind = Repeat_Node
            and then N.Low = 0
            and then not N.Unlimited
            and then Can_Fold (Nodes, Id)
          then (True, 0, Id)
          elsif N.Kind = Concat_Node
            and then Get (Nodes, N.Right).Kind in Bytes_Node | End_Node
          then
            (declare
               P : constant Prefix := Leading (Nodes, N.Left);
             begin
               With_Suffix
                 (P, Boolean'Pos (Get (Nodes, N.Right).Kind = Bytes_Node)))
          else None))
   with
     Ghost              => Static,
     Global             => null,
     Subprogram_Variant => (Decreases => Id);
   pragma Precondition (Static => Tree_Valid (Nodes));
   pragma
     Postcondition
       (Static =>
          (if Leading'Result.Target = 0
           then Leading'Result = None
           else
             Leading'Result.Fits
             and then Leading'Result.Target <= Id
             and then Leading'Result.Target <= Nodes.Capacity
             and then Get (Nodes, Leading'Result.Target).Low = 0
             and then not Get (Nodes, Leading'Result.Target).Unlimited
             and then Can_Fold (Nodes, Leading'Result.Target)));

   --  Walk the left spine iteratively. A long literal should not
   --  need a stack frame per byte just to rule out a leading repeat.
   function Find_Leading (Nodes : Tree; Root : Live_Node) return Prefix
   with
     Global => null,
     Pre    => (Static => Tree_Valid (Nodes)),
     Post   => (Static => Find_Leading'Result = Leading (Nodes, Root))
   is
      Id   : Live_Node := Root;
      Tail : Width := 0;
   begin
      loop
         pragma Loop_Variant (Decreases => Id);
         pragma
           Loop_Invariant
             (Static =>
                Leading (Nodes, Root)
                = With_Suffix (Leading (Nodes, Id), Tail));
         declare
            N : constant Node := Get (Nodes, Id);
         begin
            if N.Kind = Concat_Node then
               declare
                  Kind : constant Node_Kind := Get (Nodes, N.Right).Kind;
               begin
                  if Kind = Bytes_Node then
                     if Tail = Width'Last then
                        return None;
                     end if;
                     pragma
                       Assert
                         (Static =>
                            With_Suffix (Leading (Nodes, Id), Tail)
                            = With_Suffix (Leading (Nodes, N.Left), Tail + 1));
                     Tail := Tail + 1;
                  elsif Kind /= End_Node then
                     return None;
                  end if;
                  Id := N.Left;
               end;
            elsif N.Kind = Repeat_Node
              and then N.Low = 0
              and then not N.Unlimited
              and then Can_Fold (Nodes, Id)
            then
               return (True, Tail, Id);
            else
               return None;
            end if;
         end;
      end loop;
   end Find_Leading;

   function Original (Nodes : Tree; How : Change) return Tree
   is (if How.Target not in Nodes.Data'Range
       then Nodes
       else
         (Nodes
          with delta
            Data =>
              (Nodes.Data
               with delta
                 How.Target =>
                   (Nodes.Data (How.Target)
                    with delta
                      Left      => How.Child,
                      Low       => How.Low,
                      Unlimited => How.Guard.Period /= 0))));

   function Changed (Before, After : Tree; Id : Live_Node) return Boolean
   is (Tree_Valid (Before)
       and then Tree_Valid (After)
       and then Can_Fold (Before, Id)
       and then Same_Classes (Before, After)
       and then Get (After, Id)
                = (Get (Before, Id)
                   with delta
                     Low       => 0,
                     Unlimited => True,
                     Left      => Repetition (Before, Get (Before, Id)).Unit)
       and then (for all K in Live_Node =>
                   (if K /= Id then Get (Before, K) = Get (After, K))))
   with Ghost => Static;

   function Valid (Nodes : Tree; Root : Live_Node; How : Change) return Boolean
   is (declare
         B : constant Tree := Original (Nodes, How);
       begin
         (if How.Target = 0
          then How.Guard = Unrestricted
          else
            Changed (B, Nodes, How.Target)
            and then (if How.Guard.Whole_Only
                      then
                        Leading (B, Root).Target = How.Target
                        and then How.Guard
                                 = (Guard_For
                                      (Get (B, How.Target),
                                       Repetition (B, Get (B, How.Target)),
                                       Leading (B, Root).Fixed)
                                    with delta Whole_Only => True)
                      else
                        Select_Run (B, Root).Target = How.Target
                        and then Get (B, Root).Kind = Concat_Node
                        and then How.Guard
                                 = (Guard_For
                                      (Get (B, How.Target),
                                       Repetition (B, Get (B, How.Target)),
                                       Select_Run (B, Root).Fixed)
                                    with delta
                                      Marker =>
                                        Stop_At
                                          (Get (B, Get (B, Root).Right))))));

   --  Tree equality is only needed at the observed nodes. In particular,
   --  no properties of the storage outside the tree are required.
   procedure Lemma_Inspect_Frame (A, B : Tree; Id : Live_Node)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Same_Classes (A, B)
       and then (for all J in Live_Node => Get (A, J) = Get (B, J)),
     Post               => Inspect (A, Id) = Inspect (B, Id)
   is
      N : constant Node := Get (A, Id);
   begin
      if N.Kind = Concat_Node then
         Lemma_Inspect_Frame (A, B, N.Left);
         pragma Assert (Get (A, N.Right) = Get (B, N.Right));
         if Get (A, N.Right).Kind = Repeat_Node then
            Lemma_Form_Frame (A, B, Get (A, N.Right).Left);
         end if;
         pragma Assert (Can_Fold (A, N.Right) = Can_Fold (B, N.Right));
      end if;
   end Lemma_Inspect_Frame;

   procedure Lemma_Select_Frame (A, B : Tree; Root : Live_Node)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Get (A, Root).Kind = Concat_Node
       and then Same_Classes (A, B)
       and then (for all J in Live_Node => Get (A, J) = Get (B, J)),
     Post  => Select_Run (A, Root) = Select_Run (B, Root)
   is
      N : constant Node := Get (A, Root);
      C : constant Character := Get (A, N.Right).Literal;
   begin
      Lemma_Inspect_Frame (A, B, N.Left);
      pragma
        Assert
          (Get (B, Root) = N and then Get (B, N.Right) = Get (A, N.Right));
      pragma Assert (Excludes (A, N.Left, C) = Excludes (B, N.Left, C));
   end Lemma_Select_Frame;

   procedure Lemma_Leading_Frame (A, B : Tree; Id : Live_Node)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Same_Classes (A, B)
       and then (for all J in Live_Node => Get (A, J) = Get (B, J)),
     Post               => Leading (A, Id) = Leading (B, Id)
   is
      N : constant Node := Get (A, Id);
   begin
      if N.Kind = Concat_Node then
         Lemma_Leading_Frame (A, B, N.Left);
         pragma Assert (Get (A, N.Right) = Get (B, N.Right));
      elsif N.Kind = Repeat_Node then
         Lemma_Form_Frame (A, B, N.Left);
         pragma Assert (Can_Fold (A, Id) = Can_Fold (B, Id));
      end if;
   end Lemma_Leading_Frame;

   procedure Simplify (Nodes : in out Tree; Root : Live_Node; How : out Change)
   is
      Anchored : constant Prefix := Select_Run (Nodes, Root);
      P        : constant Prefix :=
        (if Anchored.Target /= 0
         then Anchored
         else Find_Leading (Nodes, Root));
      Before   : constant Tree := Nodes
      with Ghost => Static;
   begin
      How := (others => <>);
      if P.Target /= 0 then
         declare
            F : constant Form := Repetition (Nodes, Nodes.Data (P.Target));
            N : Node renames Nodes.Data (P.Target);
         begin
            pragma Assert (Static => F.Size > 0);
            How := (P.Target, N.Left, N.Low, Guard_For (N, F, P.Fixed));
            if Anchored.Target = 0 then
               How.Guard.Whole_Only := True;
            else
               How.Guard.Marker :=
                 Stop_At (Get (Nodes, Get (Nodes, Root).Right));
            end if;
            N.Left := F.Unit;
            N.Low := 0;
            N.Unlimited := True;
         end;
         pragma
           Assert
             (Static =>
                Get (Nodes, P.Target)
                = (Get (Before, P.Target)
                   with delta
                     Left      =>
                       Repetition (Before, Get (Before, P.Target)).Unit,
                     Low       => 0,
                     Unlimited => True));
         pragma
           Assert
             (Static =>
                (for all J in Live_Node =>
                   (if J /= P.Target then Get (Before, J) = Get (Nodes, J))));
         pragma
           Assert (Static => Node_Valid (Get (Nodes, P.Target), P.Target - 1));
         pragma Assert (Static => Tree_Valid (Nodes));
         pragma Assert (Static => Changed (Before, Nodes, P.Target));
         pragma
           Assert
             (Static =>
                (for all J in Live_Node =>
                   Get (Before, J) = Get (Original (Nodes, How), J)));
         pragma Assert (Static => Tree_Valid (Original (Nodes, How)));
         Lemma_Form_Frame (Before, Original (Nodes, How), How.Child);
         pragma
           Assert (Static => Changed (Original (Nodes, How), Nodes, P.Target));
         declare
            B : constant Tree := Original (Nodes, How)
            with Ghost => Static;
            N : constant Node := Get (B, P.Target)
            with Ghost => Static;
            F : constant Form := Repetition (B, N)
            with Ghost => Static;
         begin
            pragma Assert (Static => N = Get (Before, P.Target));
            pragma Assert (Static => F = Repetition (Before, N));
            if How.Guard.Whole_Only then
               Lemma_Leading_Frame (Before, B, Root);
               pragma Assert (Static => Leading (B, Root) = P);
               pragma
                 Assert
                   (Static =>
                      How.Guard
                      = (Guard_For (N, F, P.Fixed)
                         with delta Whole_Only => True));
               pragma Assert (Static => Valid (Nodes, Root, How));
            else
               Lemma_Select_Frame (Before, B, Root);
               pragma Assert (Static => Select_Run (B, Root) = P);
               pragma Assert (Static => Get (B, Root).Kind = Concat_Node);
               pragma
                 Assert
                   (Static =>
                      How.Guard
                      = (Guard_For (N, F, P.Fixed)
                         with delta
                           Marker => Stop_At (Get (B, Get (B, Root).Right))));
               pragma Assert (Static => Valid (Nodes, Root, How));
            end if;
         end;
         Lemma_Byte_Nodes (Before, Nodes, Root, Root);
      end if;
   end Simplify;

   function Join
     (T : Tree; N : Node; Text : String; First, Mid, Last : Natural)
      return Boolean
   is (Matches (T, N.Left, Text, First, Mid)
       and then Matches (T, N.Right, Text, Mid, Last))
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (T)
       and then N.Left /= 0
       and then N.Right /= 0
       and then First <= Mid
       and then Mid <= Last
       and then Last <= Text'Length;

   --  The finite repetition keeps this entire, unchanged subtree.
   --  Any successful span has its reported width. If a delimiter
   --  is excluded by the byte tests, it is absent from the span.
   procedure Lemma_Body
     (A, B        : Tree;
      Id          : Live_Node;
      Text        : String;
      First, Last : Natural;
      C           : Character)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Same_Classes (A, B)
       and then (for all J in 1 .. Id => Get (A, J) = Get (B, J))
       and then Word_Size (A, Id) > 0
       and then First <= Last
       and then Last <= Text'Length,
     Post               =>
       Matches (A, Id, Text, First, Last) = Matches (B, Id, Text, First, Last)
       and then (if Matches (A, Id, Text, First, Last)
                 then
                   Last - First = Word_Size (A, Id)
                   and then (if Excludes (A, Id, C)
                             then
                               (for all I in First .. Last - 1 =>
                                  Text (Text'First + I) /= C)))
   is
      N : constant Node := Get (A, Id);
   begin
      pragma Assert (N = Get (B, Id));
      if N.Kind = Bytes_Node then
         if Excludes (A, Id, C) and then Matches (A, Id, Text, First, Last)
         then
            pragma Assert (not Alphabet (A, N) (C));
            pragma Assert (Text (Text'First + First) /= C);
            pragma
              Assert
                (for all I in First .. Last - 1 => Text (Text'First + I) /= C);
         end if;
         return;
      end if;
      pragma Assert (N.Kind in Alt_Node | Concat_Node);
      pragma
        Assert (Word_Size (A, N.Left) > 0 and then Word_Size (A, N.Right) > 0);
      pragma
        Assert
          (if Excludes (A, Id, C)
             then Excludes (A, N.Left, C) and then Excludes (A, N.Right, C));
      if N.Kind = Alt_Node then
         Lemma_Body (A, B, N.Left, Text, First, Last, C);
         Lemma_Body (A, B, N.Right, Text, First, Last, C);
         pragma
           Assert
             (if Excludes (A, Id, C)
                  and then Matches (A, Id, Text, First, Last)
                then
                  (for all I in First .. Last - 1 =>
                     Text (Text'First + I) /= C));
      elsif Matches (A, Id, Text, First, Last)
        or else Matches (B, Id, Text, First, Last)
      then
         pragma Assert (N.Kind = Concat_Node);
         for Mid in First .. Last loop
            if Join (A, N, Text, First, Mid, Last)
              or else Join (B, N, Text, First, Mid, Last)
            then
               Lemma_Body (A, B, N.Left, Text, First, Mid, C);
               Lemma_Body (A, B, N.Right, Text, Mid, Last, C);
               pragma
                 Assert
                   (Join (A, N, Text, First, Mid, Last)
                      and then Join (B, N, Text, First, Mid, Last));
               if Excludes (A, Id, C) then
                  pragma
                    Assert
                      (for all I in First .. Mid - 1 =>
                         Text (Text'First + I) /= C);
                  pragma
                    Assert
                      (for all I in Mid .. Last - 1 =>
                         Text (Text'First + I) /= C);
                  pragma
                    Assert
                      (for all I in First .. Last - 1 =>
                         Text (Text'First + I) /= C);
               end if;
               return;
            end if;
            pragma
              Loop_Invariant
                (for all J in First .. Mid =>
                   not (Matches (A, N.Left, Text, First, J)
                        and then Matches (A, N.Right, Text, J, Last))
                   and then not (Matches (B, N.Left, Text, First, J)
                                 and then Matches
                                            (B, N.Right, Text, J, Last)));
         end loop;
         pragma Assert (False);
      end if;
   end Lemma_Body;

   subtype Copy_Count is Natural range 0 .. Max_Repetition;

   --  Strip one body of width Size from both repetitions at once.
   --  The star enforces the spelling and divisibility of the span.
   --  An interval on the number of bytes then suffices for the count.
   procedure Lemma_Finite
     (Before, After : Tree;
      Id            : Live_Node;
      Text          : String;
      First, Last   : Natural;
      Low, High     : Copy_Count;
      Size          : Unit_Size)
   with
     Ghost              => Static,
     Pre                =>
       Changed (Before, After, Id)
       and then not Get (Before, Id).Unlimited
       and then Size = Word_Size (Before, Get (Before, Id).Left)
       and then First <= Last
       and then Last <= Text'Length
       and then Size > 0
       and then Low <= High,
     Post               =>
       Repeated_Matches (Before, Id, Text, First, Last, Low, High, False)
       = (Last - First in Low * Size .. High * Size
          and then Repeated_Matches
                     (After,
                      Id,
                      Text,
                      First,
                      Last,
                      0,
                      Get (After, Id).High,
                      True)),
     Subprogram_Variant => (Decreases => High)
   is
      Atom : constant Live_Node := Get (Before, Id).Left;
      Max  : constant Natural := Get (After, Id).High;
   begin
      pragma Assert (Get (After, Id).Left = Atom);
      for Mid in First .. Last loop
         Lemma_Body (Before, After, Atom, Text, First, Mid, Character'First);
         pragma
           Loop_Invariant
             (for all K in First .. Mid =>
                Matches (Before, Atom, Text, First, K)
                = Matches (After, Atom, Text, First, K)
                and then (if Matches (Before, Atom, Text, First, K)
                          then K - First = Size));
      end loop;
      if Last - First >= Size and then High > 0 then
         declare
            Next : constant Copy_Count := (if Low = 0 then 0 else Low - 1);
            Cut  : constant Natural := First + Size;
         begin
            pragma
              Assert
                (Repeated_Matches
                   (Before, Id, Text, First, Last, Low, High, False)
                   = (Matches (Before, Atom, Text, First, Cut)
                      and then Repeated_Matches
                                 (Before,
                                  Id,
                                  Text,
                                  Cut,
                                  Last,
                                  Next,
                                  High - 1,
                                  False)));
            pragma
              Assert
                (Repeated_Matches (After, Id, Text, First, Last, 0, Max, True)
                   = (Matches (After, Atom, Text, First, Cut)
                      and then Repeated_Matches
                                 (After, Id, Text, Cut, Last, 0, Max, True)));
            Lemma_Finite
              (Before, After, Id, Text, Cut, Last, Next, High - 1, Size);
            pragma Assert (High * Size = (High - 1) * Size + Size);
            pragma Assert (if Low > 0 then Low * Size = Next * Size + Size);
         end;
      end if;
   end Lemma_Finite;

   procedure Lemma_Word
     (Nodes       : Tree;
      Id          : Live_Node;
      Set         : Byte_Set;
      Text        : String;
      First, Last : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Tree_Valid (Nodes)
       and then Describe (Nodes, Id).Size /= 0
       and then Alphabet (Nodes, Get (Nodes, Describe (Nodes, Id).Unit)) = Set
       and then First <= Last
       and then Last <= Text'Length,
     Post               =>
       Describes
         (Describe (Nodes, Id),
          Set,
          Text,
          First,
          Last,
          Matches (Nodes, Id, Text, First, Last))
   is
      N     : constant Node := Get (Nodes, Id);
      P     : constant Form := Describe (Nodes, Id);
      Found : Boolean := False;
   begin
      if N.Kind = Bytes_Node then
         pragma Assert (P.Size = 1);
         pragma
           Assert
             (if Last - First = 1
                then
                  Uniform (Set, Text, First, Last)
                  = Set (Text (Text'First + First)));
         return;
      end if;
      pragma Assert (N.Kind in Alt_Node | Concat_Node);
      declare
         X : constant Form := Describe (Nodes, N.Left);
         Y : constant Form := Describe (Nodes, N.Right);
      begin
         pragma Assert (X.Size > 0 and then Y.Size > 0);
         pragma Assert (Set = Alphabet (Nodes, Get (Nodes, X.Unit)));
         pragma Assert (Set = Alphabet (Nodes, Get (Nodes, Y.Unit)));
         if N.Kind = Alt_Node then
            Lemma_Word (Nodes, N.Left, Set, Text, First, Last);
            Lemma_Word (Nodes, N.Right, Set, Text, First, Last);
            pragma Assert (P.Size = X.Size or else P.Size = Y.Size);
            pragma
              Assert
                (Describes
                   (P,
                    Set,
                    Text,
                    First,
                    Last,
                    Matches (Nodes, Id, Text, First, Last)));
         else
            pragma
              Assert
                (P.Exact
                   and then X.Exact
                   and then Y.Exact
                   and then P.Size = X.Size + Y.Size);
            for Mid in First .. Last loop
               Lemma_Word (Nodes, N.Left, Set, Text, First, Mid);
               Lemma_Word (Nodes, N.Right, Set, Text, Mid, Last);
               pragma
                 Assert
                   (Uniform (Set, Text, First, Last)
                      = (Uniform (Set, Text, First, Mid)
                         and then Uniform (Set, Text, Mid, Last)));
               pragma
                 Assert
                   ((Matches (Nodes, N.Left, Text, First, Mid)
                     and then Matches (Nodes, N.Right, Text, Mid, Last))
                      = (Last - First = P.Size
                         and then Mid - First = X.Size
                         and then Uniform (Set, Text, First, Last)));
               Found :=
                 Found
                 or else (Matches (Nodes, N.Left, Text, First, Mid)
                          and then Matches (Nodes, N.Right, Text, Mid, Last));
               pragma
                 Loop_Invariant
                   (Found
                      = (Last - First = P.Size
                         and then Mid - First >= X.Size
                         and then Uniform (Set, Text, First, Last)));
               pragma
                 Loop_Invariant
                   (Found
                      = (for some J in First .. Mid =>
                           Matches (Nodes, N.Left, Text, First, J)
                           and then Matches (Nodes, N.Right, Text, J, Last)));
            end loop;
            pragma Assert (Matches (Nodes, Id, Text, First, Last) = Found);
         end if;
      end;
   end Lemma_Word;
   --  Peel a single word from a successful run. Conversely, whenever
   --  the length is a multiple, choose a word of the reported size.
   procedure Lemma_Period (Length, Size : Positive)
   with
     Ghost => Static,
     Post  =>
       (if Length < Size
        then Length mod Size /= 0
        else (Length - Size) mod Size = Length mod Size)
   is
   begin
      null;
   end Lemma_Period;

   procedure Lemma_Star
     (Nodes       : Tree;
      Id          : Live_Node;
      Set         : Byte_Set;
      Text        : String;
      First, Last : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last - First),
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then Get (Nodes, Id).Unlimited
       and then Get (Nodes, Id).Low = 0
       and then Describe (Nodes, Get (Nodes, Id).Left).Size > 0
       and then Alphabet
                  (Nodes,
                   Get (Nodes, Describe (Nodes, Get (Nodes, Id).Left).Unit))
                = Set
       and then First <= Last
       and then Last <= Text'Length,
     Post               =>
       (declare
          P : constant Form := Describe (Nodes, Get (Nodes, Id).Left);
        begin
          Matches (Nodes, Id, Text, First, Last)
          = ((Last - First) mod P.Size = 0
             and then Uniform (Set, Text, First, Last)))
   is
      N     : constant Node := Get (Nodes, Id);
      P     : constant Form := Describe (Nodes, N.Left);
      Found : Boolean := False;
      Fits  : constant Boolean :=
        (Last - First) mod P.Size = 0
        and then Uniform (Set, Text, First, Last);
   begin
      if First = Last then
         return;
      end if;
      Lemma_Period (Last - First, P.Size);
      for Mid in First + 1 .. Last loop
         Lemma_Word (Nodes, N.Left, Set, Text, First, Mid);
         Lemma_Star (Nodes, Id, Set, Text, Mid, Last);
         pragma
           Assert
             (Uniform (Set, Text, First, Last)
                = (Uniform (Set, Text, First, Mid)
                   and then Uniform (Set, Text, Mid, Last)));
         pragma
           Assert
             (if Matches (Nodes, N.Left, Text, First, Mid)
                then (Last - Mid) mod P.Size = (Last - First) mod P.Size);
         Found :=
           Found
           or else (Matches (Nodes, N.Left, Text, First, Mid)
                    and then Matches (Nodes, Id, Text, Mid, Last));
         pragma
           Loop_Invariant
             ((if Found then Fits)
                and then (if Fits and then Mid - First >= P.Size then Found));
         pragma
           Loop_Invariant
             (Found
                = (for some J in First + 1 .. Mid =>
                     Matches (Nodes, N.Left, Text, First, J)
                     and then Repeated_Matches
                                (Nodes, Id, Text, J, Last, 0, N.High, True)));
      end loop;
      pragma Assert (Matches (Nodes, Id, Text, First, Last) = Found);
   end Lemma_Star;

   procedure Lemma_Run
     (Before, After : Tree;
      K             : Live_Node;
      Text          : String;
      First, Last   : Natural)
   with
     Ghost => Static,
     Pre   =>
       Changed (Before, After, K)
       and then First <= Last
       and then Last <= Text'Length,
     Post  =>
       (declare
          N : constant Node := Get (Before, K);
          F : constant Form := Repetition (Before, N);
        begin
          Matches (Before, K, Text, First, Last)
          = (Allows (Guard_For (N, F, 0), Last - First)
             and then Matches (After, K, Text, First, Last)))
   is
      N   : constant Node := Get (Before, K);
      F   : constant Form := Repetition (Before, N);
      Set : constant Byte_Set := Alphabet (Before, Get (Before, F.Unit));
   begin
      pragma Assert (Get (After, K).Left = F.Unit);
      if not N.Unlimited then
         pragma Assert (F.Unit = N.Left);
         Lemma_Finite
           (Before, After, K, Text, First, Last, N.Low, N.High, F.Size);
         pragma
           Assert
             (Allows (Guard_For (N, F, 0), Last - First)
                = (Last - First in N.Low * F.Size .. N.High * F.Size));
         pragma
           Assert
             (Matches (Before, K, Text, First, Last)
                = (Last - First in N.Low * F.Size .. N.High * F.Size
                   and then Matches (After, K, Text, First, Last)));
      else
         pragma Assert (F.Size > 0 and then F.Unit < K);
         pragma Assert (Get (After, F.Unit) = Get (Before, F.Unit));
         pragma Assert (Describe (After, F.Unit) = (F.Unit, 1, True));
         Lemma_Star (Before, K, Set, Text, First, Last);
         Lemma_Star (After, K, Set, Text, First, Last);
         pragma
           Assert
             (Matches (After, K, Text, First, Last)
                = Uniform (Set, Text, First, Last));
         if F.Size = 1 then
            pragma Assert ((Last - First) mod F.Size = 0);
         end if;
         pragma
           Assert
             (Allows (Guard_For (N, F, 0), Last - First)
                = ((Last - First) mod F.Size = 0));
      end if;
   end Lemma_Run;

   --  Moving the start by a fixed width moves both bounds by the same
   --  amount. The period, when present, applies to the remaining bytes.
   procedure Lemma_Shift (N : Node; F : Form; Base : Width; Last : Natural)
   with
     Ghost => Static,
     Pre   => (F.Size > 0 and then (N.Unlimited or else N.High > 0)),
     Post  =>
       Allows (Guard_For (N, F, Base), Last)
       = (Last >= Base and then Allows (Guard_For (N, F, 0), Last - Base))
   is
   begin
      null;
   end Lemma_Shift;

   --  The prefix starts at ^. Until it reaches the run its width is
   --  fixed. Afterwards the number of bytes beyond the fixed part
   --  determines whether the bounds or period are satisfied.
   function Agrees
     (P : Prefix; Bound : Node; F : Form; Last : Natural; X, Y : Boolean)
      return Boolean
   is ((if Y and then P.Target = 0 then Last = P.Fixed)
       and then X
                = (Y
                   and then (P.Target = 0
                             or else Allows
                                       (Guard_For (Bound, F, P.Fixed), Last))))
   with Ghost => Static;

   procedure Lemma_Prefix
     (Before, After : Tree;
      Id, K         : Live_Node;
      Text          : String;
      First, Last   : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Changed (Before, After, K)
       and then Inspect (Before, Id).Fits
       and then Inspect (Before, Id).Target in 0 | K
       and then First <= Last
       and then Last <= Text'Length,
     Post               =>
       Agrees
         (Inspect (Before, Id),
          Get (Before, K),
          Repetition (Before, Get (Before, K)),
          Last,
          Matches (Before, Id, Text, First, Last),
          Matches (After, Id, Text, First, Last))
   is
      N              : constant Node := Get (Before, Id);
      Bound          : constant Node := Get (Before, K);
      F              : constant Form := Repetition (Before, Bound);
      P              : constant Prefix := Inspect (Before, Id);
      Seen_B, Seen_A : Boolean := False;
   begin
      pragma
        Assert (F.Size > 0 and then (Bound.Unlimited or else Bound.High > 0));
      Lemma_Shift (Bound, F, P.Fixed, Last);
      pragma Assert (N.Kind in Start_Node | Concat_Node);
      pragma Assert (N = Get (After, Id));
      if N.Kind = Concat_Node then
         pragma Assert (Inspect (Before, N.Left).Fits);
         pragma Assert (Inspect (Before, N.Left).Target in 0 | K);
         for Mid in First .. Last loop
            Lemma_Prefix (Before, After, N.Left, K, Text, First, Mid);
            if N.Right = K then
               pragma Assert (Inspect (Before, N.Left).Target = 0);
               Lemma_Run (Before, After, K, Text, Mid, Last);
               pragma Assert (P.Fixed = Inspect (Before, N.Left).Fixed);
               pragma Assert (P.Target = K);
               pragma
                 Assert
                   (if Mid = P.Fixed
                      then
                        Allows (Guard_For (Bound, F, P.Fixed), Last)
                        = Allows (Guard_For (Bound, F, 0), Last - Mid));
               pragma
                 Assert
                   (if Matches (After, N.Left, Text, First, Mid)
                      then Mid = P.Fixed);
               pragma
                 Assert
                   (Agrees
                      (P,
                       Bound,
                       F,
                       Last,
                       Join (Before, N, Text, First, Mid, Last),
                       Join (After, N, Text, First, Mid, Last)));
            else
               pragma Assert (Get (Before, N.Right).Kind = Bytes_Node);
               pragma Assert (Get (Before, N.Right) = Get (After, N.Right));
               pragma
                 Assert
                   (Matches (Before, N.Right, Text, Mid, Last)
                      = Matches (After, N.Right, Text, Mid, Last));
               pragma Assert (P.Target = Inspect (Before, N.Left).Target);
               pragma Assert (P.Fixed = Inspect (Before, N.Left).Fixed + 1);
               pragma
                 Assert
                   (if Matches (After, N.Right, Text, Mid, Last)
                      then Mid < Last and then Last - Mid = 1);
               Lemma_Shift (Bound, F, Inspect (Before, N.Left).Fixed, Mid);
               pragma
                 Assert
                   (if Mid < Last and then Last - Mid = 1
                      then
                        Allows (Guard_For (Bound, F, P.Fixed), Last)
                        = Allows
                            (Guard_For
                               (Bound, F, Inspect (Before, N.Left).Fixed),
                             Mid));
               pragma
                 Assert
                   (Agrees
                      (P,
                       Bound,
                       F,
                       Last,
                       Join (Before, N, Text, First, Mid, Last),
                       Join (After, N, Text, First, Mid, Last)));
            end if;
            Seen_B := Seen_B or else Join (Before, N, Text, First, Mid, Last);
            Seen_A := Seen_A or else Join (After, N, Text, First, Mid, Last);
            pragma Loop_Invariant (Agrees (P, Bound, F, Last, Seen_B, Seen_A));
            pragma
              Loop_Invariant
                (Seen_B
                   = (for some J in First .. Mid =>
                        Matches (Before, N.Left, Text, First, J)
                        and then Matches (Before, N.Right, Text, J, Last)));
            pragma
              Loop_Invariant
                (Seen_A
                   = (for some J in First .. Mid =>
                        Matches (After, N.Left, Text, First, J)
                        and then Matches (After, N.Right, Text, J, Last)));
         end loop;
         pragma Assert (Matches (Before, Id, Text, First, Last) = Seen_B);
         pragma Assert (Matches (After, Id, Text, First, Last) = Seen_A);
      else
         pragma Assert (P.Target = 0 and then P.Fixed = 0);
      end if;
   end Lemma_Prefix;
   --  The trailing anchor forces the same endpoint in search mode and
   --  whole-string mode. Thus a single check on Text'Length suffices.
   procedure Lemma_End
     (Nodes : Tree; Root : Live_Node; Text : String; First, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Root).Kind = Concat_Node
       and then Get (Nodes, Get (Nodes, Root).Right).Kind = End_Node
       and then First <= Last
       and then Last <= Text'Length,
     Post  =>
       Matches (Nodes, Root, Text, First, Last)
       = (Last = Text'Length
          and then Matches (Nodes, Get (Nodes, Root).Left, Text, First, Last))
   is
      N : constant Node := Get (Nodes, Root);
   begin
      pragma
        Assert
          (for all Mid in First .. Last =>
             Matches (Nodes, N.Right, Text, Mid, Last)
             = (Last = Text'Length and then Mid = Last));
      pragma
        Assert
          (Matches (Nodes, N.Right, Text, Last, Last) = (Last = Text'Length));
   end Lemma_End;

   procedure Lemma_Loop_Excludes
     (Before, After : Tree;
      K             : Live_Node;
      C             : Character;
      Text          : String;
      First, Last   : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last - First),
     Pre                =>
       Changed (Before, After, K)
       and then Excludes (Before, K, C)
       and then First <= Last
       and then Last <= Text'Length
       and then Matches (After, K, Text, First, Last),
     Post               =>
       (for all I in First .. Last - 1 => Text (Text'First + I) /= C)
   is
      N    : constant Node := Get (After, K);
      Atom : constant Live_Node := N.Left;
   begin
      pragma Assert (N.Low = 0 and then N.Unlimited);
      pragma
        Assert
          (if Get (Before, K).Unlimited
             then Get (Before, Atom).Kind = Bytes_Node);
      pragma Assert (Word_Size (Before, Atom) > 0);
      pragma Assert (Excludes (Before, Atom, C));
      if First = Last then
         return;
      end if;
      for Mid in First + 1 .. Last loop
         pragma
           Loop_Invariant
             (for all J in First + 1 .. Mid - 1 =>
                not (Matches (After, Atom, Text, First, J)
                     and then Repeated_Matches
                                (After, K, Text, J, Last, 0, N.High, True)));
         if Matches (After, Atom, Text, First, Mid)
           and then Repeated_Matches
                      (After, K, Text, Mid, Last, 0, N.High, True)
         then
            Lemma_Body (Before, After, Atom, Text, First, Mid, C);
            Lemma_Loop_Excludes (Before, After, K, C, Text, Mid, Last);
            return;
         end if;
      end loop;
      pragma Assert (False);
   end Lemma_Loop_Excludes;

   --  An accepted prefix starts at zero. The checks in Excludes
   --  ensure that it cannot contain the final literal. This remains
   --  true after replacing the repeated expression by a loop.
   procedure Lemma_Excludes
     (Before, After : Tree;
      Id, K         : Live_Node;
      C             : Character;
      Text          : String;
      First, Last   : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Changed (Before, After, K)
       and then Inspect (Before, Id).Fits
       and then Inspect (Before, Id).Target in 0 | K
       and then Excludes (Before, Id, C)
       and then First <= Last
       and then Last <= Text'Length
       and then Matches (After, Id, Text, First, Last),
     Post               =>
       First = 0
       and then (for all I in 0 .. Last - 1 => Text (Text'First + I) /= C)
   is
      N : constant Node := Get (Before, Id);
   begin
      pragma Assert (N.Kind in Start_Node | Concat_Node);
      pragma Assert (Get (After, Id) = N);
      if N.Kind = Start_Node then
         return;
      end if;
      pragma Assert (Inspect (Before, N.Left).Fits);
      pragma Assert (Inspect (Before, N.Left).Target in 0 | K);
      pragma Assert (Excludes (Before, N.Left, C));
      for Mid in First .. Last loop
         pragma
           Loop_Invariant
             (for all J in First .. Mid - 1 =>
                not (Matches (After, N.Left, Text, First, J)
                     and then Matches (After, N.Right, Text, J, Last)));
         if Join (After, N, Text, First, Mid, Last) then
            Lemma_Excludes (Before, After, N.Left, K, C, Text, First, Mid);
            if N.Right = K then
               Lemma_Loop_Excludes (Before, After, K, C, Text, Mid, Last);
            else
               pragma Assert (Get (Before, N.Right).Kind = Bytes_Node);
               pragma Assert (Get (After, N.Right) = Get (Before, N.Right));
               pragma Assert (not Alphabet (After, Get (After, N.Right)) (C));
               pragma Assert (Mid < Last and then Last - Mid = 1);
               pragma Assert (Text (Text'First + Mid) /= C);
            end if;
            return;
         end if;
      end loop;
      pragma Assert (False);
   end Lemma_Excludes;

   --  Peel the last literal off a complete match, at its actual
   --  position in the input rather than at a chosen search boundary.
   procedure Lemma_Last_Byte
     (Nodes : Tree; Root : Live_Node; Text : String; First, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Root).Kind = Concat_Node
       and then Get (Nodes, Get (Nodes, Root).Right).Kind = Bytes_Node
       and then First <= Last
       and then Last <= Text'Length,
     Post  =>
       Matches (Nodes, Root, Text, First, Last)
       = (First < Last
          and then Alphabet (Nodes, Get (Nodes, Get (Nodes, Root).Right))
                     (Text (Text'First + (Last - 1)))
          and then Matches
                     (Nodes, Get (Nodes, Root).Left, Text, First, Last - 1))
   is
      N   : constant Node := Get (Nodes, Root);
      Set : constant Byte_Set := Alphabet (Nodes, Get (Nodes, N.Right));
   begin
      pragma
        Assert
          (for all Mid in First .. Last =>
             Matches (Nodes, N.Right, Text, Mid, Last)
             = (Mid < Last
                and then Mid = Last - 1
                and then Set (Text (Text'First + Mid))));
      if First < Last then
         pragma
           Assert
             (Matches (Nodes, N.Right, Text, Last - 1, Last)
                = Set (Text (Text'First + (Last - 1))));
      end if;
   end Lemma_Last_Byte;

   procedure Lemma_Span
     (Nodes       : Tree;
      Root        : Live_Node;
      How         : Change;
      Text        : String;
      First, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Valid (Nodes, Root, How)
       and then not How.Guard.Whole_Only
       and then First <= Last
       and then Last <= Text'Length,
     Post  =>
       Matches (Original (Nodes, How), Root, Text, First, Last)
       = (Allows (Bounds (How), Text)
          and then Matches (Nodes, Root, Text, First, Last))
   is
      B : constant Tree := Original (Nodes, How);
      N : constant Node := Get (B, Root);
   begin
      if How.Target /= 0 then
         pragma Assert (N.Kind = Concat_Node);
         pragma Assert (Get (Nodes, Root) = N);
         pragma Assert (Get (Nodes, N.Right) = Get (B, N.Right));
         pragma Assert (Select_Run (B, Root) = Inspect (B, N.Left));
         if Get (B, N.Right).Kind = End_Node then
            pragma Assert (How.Guard.Marker = 0);
            Lemma_End (B, Root, Text, First, Last);
            Lemma_End (Nodes, Root, Text, First, Last);
            Lemma_Prefix (B, Nodes, N.Left, How.Target, Text, First, Last);
            pragma
              Assert
                (Matches (B, N.Left, Text, First, Last)
                   = (Allows (How.Guard, Last)
                      and then Matches (Nodes, N.Left, Text, First, Last)));
            pragma
              Assert
                (Matches (B, Root, Text, First, Last)
                   = (Allows (How.Guard, Text)
                      and then Matches (Nodes, Root, Text, First, Last)));
         else
            declare
               C : constant Character := Get (B, N.Right).Literal;
            begin
               pragma Assert (Get (B, N.Right).Kind = Bytes_Node);
               pragma
                 Assert
                   (not Get (B, N.Right).Is_Class
                      and then Excludes (B, N.Left, C));
               pragma Assert (How.Guard.Marker = Character'Pos (C) + 1);
               Lemma_Last_Byte (B, Root, Text, First, Last);
               Lemma_Last_Byte (Nodes, Root, Text, First, Last);
               if First < Last and then Text (Text'First + (Last - 1)) = C then
                  Lemma_Prefix
                    (B, Nodes, N.Left, How.Target, Text, First, Last - 1);
                  pragma
                    Assert
                      (Matches (B, N.Left, Text, First, Last - 1)
                         = (Allows (How.Guard, Last - 1)
                            and then Matches
                                       (Nodes,
                                        N.Left,
                                        Text,
                                        First,
                                        Last - 1)));
                  if Matches (Nodes, N.Left, Text, First, Last - 1) then
                     Lemma_Excludes
                       (B,
                        Nodes,
                        N.Left,
                        How.Target,
                        C,
                        Text,
                        First,
                        Last - 1);
                     Lemma_Boundary (How.Guard, Text, Last - 1);
                  end if;
               end if;
               pragma
                 Assert
                   (Matches (B, Root, Text, First, Last)
                      = (Allows (How.Guard, Text)
                         and then Matches (Nodes, Root, Text, First, Last)));
            end;
         end if;
      end if;
   end Lemma_Span;

   procedure Lemma_Anchored
     (Nodes : Tree; Root : Live_Node; How : Change; Text : String)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Valid (Nodes, Root, How)
       and then not How.Guard.Whole_Only,
     Post  =>
       (for all First in 0 .. Text'Length =>
          (for all Last in First .. Text'Length =>
             Matches (Original (Nodes, How), Root, Text, First, Last)
             = (Allows (Bounds (How), Text)
                and then Matches (Nodes, Root, Text, First, Last))))
   is
   begin
      for First in 0 .. Text'Length loop
         for Last in First .. Text'Length loop
            Lemma_Span (Nodes, Root, How, Text, First, Last);
            pragma
              Loop_Invariant
                (for all K in First .. Last =>
                   Matches (Original (Nodes, How), Root, Text, First, K)
                   = (Allows (Bounds (How), Text)
                      and then Matches (Nodes, Root, Text, First, K)));
         end loop;
         pragma
           Loop_Invariant
             (for all I in 0 .. First =>
                (for all K in I .. Text'Length =>
                   Matches (Original (Nodes, How), Root, Text, I, K)
                   = (Allows (Bounds (How), Text)
                      and then Matches (Nodes, Root, Text, I, K))));
      end loop;
   end Lemma_Anchored;

   --  A match of the star always contains a match of the original
   --  expression with the same end and no iterations. The two
   --  expressions agree on each span after checking its length.
   procedure Lemma_Leading
     (B, A : Tree; Id, K : Live_Node; Text : String; First, Last : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Id),
     Pre                =>
       Changed (B, A, K)
       and then Leading (B, Id).Target = K
       and then First <= Last
       and then Last <= Text'Length,
     Post               =>
       (declare
          Fixed : constant Width := Leading (B, Id).Fixed;
          Bound : constant Node := Get (B, K);
          F     : constant Form := Repetition (B, Bound);
        begin
          Matches (B, Id, Text, First, Last)
          = (Allows (Guard_For (Bound, F, Fixed), Last - First)
             and then Matches (A, Id, Text, First, Last))
          and then (if Matches (A, Id, Text, First, Last)
                    then
                      Fixed <= Last - First
                      and then Matches (B, Id, Text, Last - Fixed, Last)))
   is
      N     : constant Node := Get (B, Id);
      Bound : constant Node := Get (B, K);
      F     : constant Form := Repetition (B, Bound);
      Fixed : constant Width := Leading (B, Id).Fixed;
   begin
      pragma Assert (Bound.Low = 0 and then not Bound.Unlimited);
      if Id = K then
         pragma Assert (Fixed = 0);
         Lemma_Run (B, A, K, Text, First, Last);
         Lemma_Nullable (B, K, Text, Last);
         pragma Assert (Matches (B, K, Text, Last, Last));
      else
         pragma Assert (N.Kind = Concat_Node);
         pragma Assert (Get (A, Id) = N);
         pragma Assert (Leading (B, N.Left).Target = K);
         pragma Assert (Get (B, N.Right).Kind in Bytes_Node | End_Node);
         pragma Assert (Get (B, N.Right) = Get (A, N.Right));
         if Get (B, N.Right).Kind = End_Node then
            pragma Assert (Leading (B, N.Left).Fixed = Fixed);
            Lemma_End (B, Id, Text, First, Last);
            Lemma_End (A, Id, Text, First, Last);
            Lemma_Leading (B, A, N.Left, K, Text, First, Last);
            if Matches (A, Id, Text, First, Last) then
               Lemma_End (B, Id, Text, Last - Fixed, Last);
            end if;
         else
            pragma Assert (Leading (B, N.Left).Fixed + 1 = Fixed);
            pragma
              Assert
                (Alphabet (B, Get (B, N.Right))
                   = Alphabet (A, Get (A, N.Right)));
            Lemma_Last_Byte (B, Id, Text, First, Last);
            Lemma_Last_Byte (A, Id, Text, First, Last);
            if First < Last then
               Lemma_Leading (B, A, N.Left, K, Text, First, Last - 1);
               pragma
                 Assert
                   (Allows (Guard_For (Bound, F, Fixed), Last - First)
                      = Allows
                          (Guard_For (Bound, F, Fixed - 1),
                           (Last - 1) - First));
               if Matches (A, Id, Text, First, Last) then
                  pragma Assert (Fixed <= Last - First);
                  pragma
                    Assert (Matches (B, N.Left, Text, Last - Fixed, Last - 1));
                  Lemma_Last_Byte (B, Id, Text, Last - Fixed, Last);
               end if;
            end if;
         end if;
      end if;
   end Lemma_Leading;

   procedure Lemma_Equivalent
     (Nodes : Tree;
      Root  : Live_Node;
      How   : Change;
      Text  : String;
      Whole : Boolean)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Matches);
      B : constant Tree := Original (Nodes, How);
   begin
      if not How.Guard.Whole_Only then
         Lemma_Anchored (Nodes, Root, How, Text);
         pragma
           Assert
             (Tree_Accepts (B, Root, Text, Whole)
                = (Allows (How.Guard, Text)
                   and then Tree_Accepts (Nodes, Root, Text, Whole)));
      elsif Whole then
         Lemma_Leading (B, Nodes, Root, How.Target, Text, 0, Text'Length);
      else
         for First in 0 .. Text'Length loop
            for Last in First .. Text'Length loop
               Lemma_Leading (B, Nodes, Root, How.Target, Text, First, Last);
               if Matches (Nodes, Root, Text, First, Last) then
                  pragma
                    Assert
                      (Matches
                         (B,
                          Root,
                          Text,
                          Last - Leading (B, Root).Fixed,
                          Last));
                  pragma Assert (Tree_Accepts (B, Root, Text, False));
                  pragma Assert (Tree_Accepts (Nodes, Root, Text, False));
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all K in First .. Last =>
                      not Matches (Nodes, Root, Text, First, K)
                      and not Matches (B, Root, Text, First, K));
            end loop;
            pragma
              Loop_Invariant
                (for all I in 0 .. First =>
                   (for all K in I .. Text'Length =>
                      not Matches (Nodes, Root, Text, I, K)
                      and not Matches (B, Root, Text, I, K)));
         end loop;
      end if;
   end Lemma_Equivalent;
end Spark_Re_Trees.Counted;
