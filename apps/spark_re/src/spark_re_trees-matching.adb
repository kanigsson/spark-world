with Spark_Re_Proof;

package body Spark_Re_Trees.Matching
  with SPARK_Mode
is
   use Spark_Re_Proof.Numbers;

   function Interval (First, Last : Character) return Byte_Set is
      Set : Byte_Set := Empty_Bytes;
   begin
      if First = Character'First and then Last = Character'Last then
         return [others => True];
      end if;
      Set (First .. Last) := [others => True];
      return Set;
   end Interval;

   --  If the proposed endpoints would encode a literal or a mask
   --  index, or the proposed test disagrees with even one byte,
   --  use a mask. Use_Mask stands for an index still to be assigned.
   Use_Mask : constant Operand := 512;
   function Byte_Operand (Nodes : Tree; N : Node) return Operand
   with
     Post =>
       (Static =>
          (if Byte_Operand'Result = Use_Mask
           then N.Is_Class
           else
             Mask (Byte_Operand'Result) = 0
             and then Inline_Bytes (Byte_Operand'Result)
                      = Alphabet (Nodes, N)))
   is
      Value : constant Operand := Character'Pos (N.Literal);
      K     : constant Operand := 256 * Value + Operand (N.Low);
   begin
      if not N.Is_Class then
         return Value;
      elsif N.Slot = 0 then
         --  A wildcard needs no class table access. A wide mask
         --  index range can reserve the interval code for itself.
         return (if 16#FF00# > Last_Mask then 16#FF00# else Use_Mask);
      elsif not Class_Bytes (Nodes, N) (N.Literal)
        and then Class_Bytes (Nodes, N) = not Single (N.Literal)
      then
         return 256 + Value;
      elsif K > Last_Mask
        and then Lower (K) < Upper (K)
        and then Class_Bytes (Nodes, N) = Interval (Lower (K), Upper (K))
      then
         return K;
      else
         return Use_Mask;
      end if;
   end Byte_Operand;

   function Needs_Mask (Nodes : Tree; N : Node) return Boolean
   is (N.Kind = Bytes_Node
       and then N.Is_Class
       and then Byte_Operand (Nodes, N) = Use_Mask);

   --  Share a mask with one of the four most recent classes, even
   --  across intervening literals. Each node is examined by at most
   --  four subsequent lookups, so the entire pass stays linear.
   function Earlier (Nodes : Tree; Id : Live_Node) return Node_Id
   with
     Pre  => (Static => Needs_Mask (Nodes, Get (Nodes, Id))),
     Post =>
       (Static =>
          Earlier'Result < Id
          and then (if Earlier'Result /= 0
                    then
                      Needs_Mask (Nodes, Get (Nodes, Earlier'Result))
                      and then Class_Bytes (Nodes, Get (Nodes, Earlier'Result))
                               = Class_Bytes (Nodes, Get (Nodes, Id))))
   is
      Remaining : Natural := 4;
   begin
      for J in reverse 1 .. Id - 1 loop
         pragma Loop_Invariant (Remaining > 0);
         if Needs_Mask (Nodes, Get (Nodes, J)) then
            if Class_Bytes (Nodes, Get (Nodes, J))
              = Class_Bytes (Nodes, Get (Nodes, Id))
            then
               return J;
            end if;
            Remaining := Remaining - 1;
            exit when Remaining = 0;
         end if;
      end loop;
      return 0;
   end Earlier;

   function Masks_Through (Nodes : Tree; Last : Node_Id) return Node_Id
   is (if Last = 0
       then 0
       else
         Masks_Through (Nodes, Last - 1)
         + Boolean'Pos
             (Needs_Mask (Nodes, Get (Nodes, Last))
              and then Earlier (Nodes, Last) = 0));

   function Class_Count (Nodes : Tree; Root : Live_Node) return Node_Id is
      Count : Node_Id := 0;
   begin
      for I in 1 .. Root loop
         if Needs_Mask (Nodes, Get (Nodes, I)) and then Earlier (Nodes, I) = 0
         then
            Count := Count + 1;
         end if;
         pragma Loop_Invariant (Static => Count = Masks_Through (Nodes, I));
         pragma Loop_Invariant (Static => Count <= Byte_Nodes (Nodes, I));
      end loop;
      return Count;
   end Class_Count;

   type Key_Slot is record
      Value : Operand := 0;
   end record
   with Pack, Alignment => 1;
   type Operands is array (Live_Node range <>) of Key_Slot;
   function Correct_Operands
     (Nodes : Tree; Keys : Operands; Classes : Class_Array; Last : Node_Id)
      return Boolean
   is (Keys'First = 1
       and then Last <= Keys'Last
       and then (for all I in 1 .. Last =>
                   (if Get (Nodes, I).Kind = Bytes_Node
                    then
                      Mask (Keys (I).Value) <= Classes'Last
                      and then Members (Classes, Keys (I).Value)
                               = Alphabet (Nodes, Get (Nodes, I)))))
   with Ghost => Static;

   procedure Prepare_Operands
     (Nodes   : Tree;
      Root    : Live_Node;
      Keys    : in out Operands;
      Classes : in out Class_Array;
      Status  : out Compile_Status)
   with
     Pre  =>
       Keys'First = 1
       and then Keys'Last = Root
       and then Classes'First = 1
       and then Classes'Last in Node_Id,
     Post =>
       (Static =>
          (if Class_Count (Nodes, Root) <= Classes'Length
           then
             Status = Success
             and then Correct_Operands (Nodes, Keys, Classes, Root)
           else Status = State_Limit))
   is
      Count : Node_Id := 0;
   begin
      for I in 1 .. Root loop
         --  Evaluate a range or complement just once for this instruction.
         Keys (I).Value :=
           (if Get (Nodes, I).Kind = Bytes_Node
            then Byte_Operand (Nodes, Get (Nodes, I))
            else 0);
         if Keys (I).Value = Use_Mask then
            declare
               Previous : constant Node_Id := Earlier (Nodes, I);
            begin
               if Previous /= 0 then
                  Keys (I) := Keys (Previous);
               else
                  Count := Count + 1;
                  if Count <= Classes'Last then
                     Classes (Count) := Class_Bytes (Nodes, Get (Nodes, I));
                  end if;
                  Keys (I).Value := 511 + Operand (Count);
               end if;
            end;
         end if;
         pragma
           Assert
             (Static =>
                (if Count <= Classes'Last
                 then Correct_Operands (Nodes, Keys, Classes, I - 1)));
         pragma
           Assert
             (Static =>
                (if Count <= Classes'Last
                   and then Get (Nodes, I).Kind = Bytes_Node
                 then
                   Members (Classes, Keys (I).Value)
                   = Alphabet (Nodes, Get (Nodes, I))));
         pragma Loop_Invariant (Static => Count = Masks_Through (Nodes, I));
         pragma Loop_Invariant (Count <= I);
         pragma
           Loop_Invariant
             (Static =>
                (if Count <= Classes'Last
                 then
                   Correct_Operands (Nodes, Keys, Classes, I)
                   and then (for all J in 1 .. I =>
                               Mask (Keys (J).Value) <= Count)));
      end loop;
      Status := (if Count <= Classes'Last then Success else State_Limit);
   end Prepare_Operands;

   function Decode (C : Cell; Classes : Class_Array) return Instruction
   is ((C.Op, Members (Classes, C.Arg), C.Next_1.Id, Next_2 (C)))
   with Ghost => Static;

   --  Proofs use a total array over state identifiers. Slots beyond the
   --  caller's capacity have no edges and never occur on a compiled path.
   function Image
     (Code : Code_Storage; Classes : Class_Array) return Code_Array
   with
     Ghost => Static,
     Post  =>
       (for all Id in Code'Range =>
          Image'Result (Id) = Decode (Code (Id), Classes))
   is
   begin
      return
        [for Id in Live_State =>
           (if Id in Code'Range
            then Decode (Code (Id), Classes)
            else (others => <>))];
   end Image;

   function Closed_Interval
     (Code : Code_Array; Base, Limit, Next : State_Id) return Boolean
   is (for all K in 1 .. Limit =>
         (if K > Base
          then
            Code (K).Op in Consume | Split | At_Start | At_End
            and then (Code (K).Next_1 = Next
                      or Code (K).Next_1 in Base + 1 .. Limit)
            and then (if Code (K).Op = Split
                      then
                        Code (K).Next_2 = Next
                        or Code (K).Next_2 in Base + 1 .. Limit)))
   with Ghost => Static;

   function Fragment_Closed
     (Self : Program; Base, Next : State_Id) return Boolean
   is (Closed_Interval
         (Image (Self.Code, Self.Classes), Base, Self.Count, Next))
   with Ghost => Static;

   --  Mathematical budgets allow compositional path witnesses without an
   --  artificial machine-integer ceiling. All uses are erased static ghost code.
   subtype Path_Steps is Big_Natural;

   function Fragment_Path
     (Code              : Code_Array;
      Entry_State, Stop : State_Id;
      Text              : String;
      First, Last       : Natural;
      Fuel              : Path_Steps) return Boolean
   is (if Entry_State = Stop
       then First = Last
       elsif Entry_State = 0 or else Fuel = 0
       then False
       else
         (case Code (Entry_State).Op is
            when Dead | Accept_State => False,
            when Consume             =>
              First < Last
              and then Code (Entry_State).Bytes (Text (Text'First + First))
              and then Fragment_Path
                         (Code,
                          Code (Entry_State).Next_1,
                          Stop,
                          Text,
                          First + 1,
                          Last,
                          Fuel - 1),
            when Split               =>
              Fragment_Path
                (Code,
                 Code (Entry_State).Next_1,
                 Stop,
                 Text,
                 First,
                 Last,
                 Fuel - 1)
              or else Fragment_Path
                        (Code,
                         Code (Entry_State).Next_2,
                         Stop,
                         Text,
                         First,
                         Last,
                         Fuel - 1),
            when At_Start            =>
              First = 0
              and then Fragment_Path
                         (Code,
                          Code (Entry_State).Next_1,
                          Stop,
                          Text,
                          First,
                          Last,
                          Fuel - 1),
            when At_End              =>
              First = Text'Length
              and then Fragment_Path
                         (Code,
                          Code (Entry_State).Next_1,
                          Stop,
                          Text,
                          First,
                          Last,
                          Fuel - 1)))
   with
     Ghost              => Static,
     Pre                => First <= Last and Last <= Text'Length,
     Subprogram_Variant => (Decreases => Fuel);

   procedure Lemma_Path_Monotone
     (Code              : Code_Array;
      Entry_State, Stop : State_Id;
      Text              : String;
      First, Last       : Natural;
      Small, Large      : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       First <= Last and Last <= Text'Length and Small <= Large,
     Post               =>
       (if Fragment_Path (Code, Entry_State, Stop, Text, First, Last, Small)
        then
          Fragment_Path (Code, Entry_State, Stop, Text, First, Last, Large)),
     Subprogram_Variant => (Decreases => Small)
   is
   begin
      if Entry_State /= Stop and Entry_State /= 0 and Small > 0 then
         case Code (Entry_State).Op is
            when Consume             =>
               if First < Last then
                  Lemma_Path_Monotone
                    (Code,
                     Code (Entry_State).Next_1,
                     Stop,
                     Text,
                     First + 1,
                     Last,
                     Small - 1,
                     Large - 1);
               end if;

            when Split               =>
               Lemma_Path_Monotone
                 (Code,
                  Code (Entry_State).Next_1,
                  Stop,
                  Text,
                  First,
                  Last,
                  Small - 1,
                  Large - 1);
               Lemma_Path_Monotone
                 (Code,
                  Code (Entry_State).Next_2,
                  Stop,
                  Text,
                  First,
                  Last,
                  Small - 1,
                  Large - 1);

            when At_Start | At_End   =>
               Lemma_Path_Monotone
                 (Code,
                  Code (Entry_State).Next_1,
                  Stop,
                  Text,
                  First,
                  Last,
                  Small - 1,
                  Large - 1);

            when Dead | Accept_State =>
               null;
         end case;
      end if;
   end Lemma_Path_Monotone;

   procedure Lemma_Path_Frame
     (Before, After           : Program;
      Base, Entry_State, Stop : State_Id;
      Text                    : String;
      First, Last             : Natural;
      Fuel                    : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       First <= Last
       and Last <= Text'Length
       and Stop <= Base
       and Base <= Before.Count
       and (Entry_State = Stop
            or (Entry_State > Base and Entry_State <= Before.Count))
       and Fragment_Closed (Before, Base, Stop)
       and (for all K in 1 .. Before.Count =>
              (if K > Base
               then
                 Image (Before.Code, Before.Classes) (K)
                 = Image (After.Code, After.Classes) (K))),
     Post               =>
       Fragment_Path
         (Image (Before.Code, Before.Classes),
          Entry_State,
          Stop,
          Text,
          First,
          Last,
          Fuel)
       = Fragment_Path
           (Image (After.Code, After.Classes),
            Entry_State,
            Stop,
            Text,
            First,
            Last,
            Fuel),
     Subprogram_Variant => (Decreases => Fuel)
   is
   begin
      if Entry_State /= Stop and Fuel > 0 then
         case Image (Before.Code, Before.Classes) (Entry_State).Op is
            when Consume             =>
               if First < Last then
                  Lemma_Path_Frame
                    (Before,
                     After,
                     Base,
                     Image (Before.Code, Before.Classes) (Entry_State).Next_1,
                     Stop,
                     Text,
                     First + 1,
                     Last,
                     Fuel - 1);
               end if;

            when Split               =>
               Lemma_Path_Frame
                 (Before,
                  After,
                  Base,
                  Image (Before.Code, Before.Classes) (Entry_State).Next_1,
                  Stop,
                  Text,
                  First,
                  Last,
                  Fuel - 1);
               Lemma_Path_Frame
                 (Before,
                  After,
                  Base,
                  Image (Before.Code, Before.Classes) (Entry_State).Next_2,
                  Stop,
                  Text,
                  First,
                  Last,
                  Fuel - 1);

            when At_Start | At_End   =>
               Lemma_Path_Frame
                 (Before,
                  After,
                  Base,
                  Image (Before.Code, Before.Classes) (Entry_State).Next_1,
                  Stop,
                  Text,
                  First,
                  Last,
                  Fuel - 1);

            when Dead | Accept_State =>
               null;
         end case;
      end if;
   end Lemma_Path_Frame;
   --  Standalone frame theorem. The compiler uses the shape lemmas below.
   pragma Unreferenced (Lemma_Path_Frame);

   procedure Lemma_Path_Compose
     (Code                            : Code_Array;
      Limit                           : State_Id;
      Base, Entry_State, Middle, Stop : State_Id;
      Text                            : String;
      First, Cut, Last                : Natural;
      Left_Fuel, Right_Fuel           : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       First <= Cut
       and then Cut <= Last
       and then Last <= Text'Length
       and then Middle <= Base
       and then Stop <= Base
       and then Base <= Limit
       and then (Entry_State = Middle
                 or (Entry_State > Base and then Entry_State <= Limit))
       and then Closed_Interval (Code, Base, Limit, Middle)
       and then Fragment_Path
                  (Code, Entry_State, Middle, Text, First, Cut, Left_Fuel)
       and then Fragment_Path
                  (Code, Middle, Stop, Text, Cut, Last, Right_Fuel),
     Post               =>
       Fragment_Path
         (Code, Entry_State, Stop, Text, First, Last, Left_Fuel + Right_Fuel),
     Subprogram_Variant => (Decreases => Left_Fuel)
   is
   begin
      if Entry_State = Middle then
         Lemma_Path_Monotone
           (Code,
            Middle,
            Stop,
            Text,
            Cut,
            Last,
            Right_Fuel,
            Left_Fuel + Right_Fuel);
      else
         case Code (Entry_State).Op is
            when Consume             =>
               Lemma_Path_Compose
                 (Code,
                  Limit,
                  Base,
                  Code (Entry_State).Next_1,
                  Middle,
                  Stop,
                  Text,
                  First + 1,
                  Cut,
                  Last,
                  Left_Fuel - 1,
                  Right_Fuel);

            when Split               =>
               if Fragment_Path
                    (Code,
                     Code (Entry_State).Next_1,
                     Middle,
                     Text,
                     First,
                     Cut,
                     Left_Fuel - 1)
               then
                  Lemma_Path_Compose
                    (Code,
                     Limit,
                     Base,
                     Code (Entry_State).Next_1,
                     Middle,
                     Stop,
                     Text,
                     First,
                     Cut,
                     Last,
                     Left_Fuel - 1,
                     Right_Fuel);
               else
                  Lemma_Path_Compose
                    (Code,
                     Limit,
                     Base,
                     Code (Entry_State).Next_2,
                     Middle,
                     Stop,
                     Text,
                     First,
                     Cut,
                     Last,
                     Left_Fuel - 1,
                     Right_Fuel);
               end if;

            when At_Start | At_End   =>
               Lemma_Path_Compose
                 (Code,
                  Limit,
                  Base,
                  Code (Entry_State).Next_1,
                  Middle,
                  Stop,
                  Text,
                  First,
                  Cut,
                  Last,
                  Left_Fuel - 1,
                  Right_Fuel);

            when Dead | Accept_State =>
               null;
         end case;
      end if;
   end Lemma_Path_Compose;

   procedure Lemma_Path_Decompose
     (Code                            : Code_Array;
      Limit                           : State_Id;
      Base, Entry_State, Middle, Stop : State_Id;
      Text                            : String;
      First, Last                     : Natural;
      Fuel                            : Path_Steps;
      Cut                             : out Natural;
      Left_Fuel                       : out Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       First <= Last
       and then Last <= Text'Length
       and then Middle <= Base
       and then Stop <= Base
       and then Base <= Limit
       and then (Entry_State = Middle
                 or (Entry_State > Base and then Entry_State <= Limit))
       and then Closed_Interval (Code, Base, Limit, Middle)
       and then Fragment_Path
                  (Code, Entry_State, Stop, Text, First, Last, Fuel),
     Post               =>
       Cut in First .. Last
       and then Left_Fuel <= Fuel
       and then Fragment_Path
                  (Code, Entry_State, Middle, Text, First, Cut, Left_Fuel)
       and then Fragment_Path
                  (Code, Middle, Stop, Text, Cut, Last, Fuel - Left_Fuel),
     Subprogram_Variant => (Decreases => Fuel)
   is
   begin
      if Entry_State = Middle then
         Cut := First;
         Left_Fuel := 0;
      else
         case Code (Entry_State).Op is
            when Consume             =>
               Lemma_Path_Decompose
                 (Code,
                  Limit,
                  Base,
                  Code (Entry_State).Next_1,
                  Middle,
                  Stop,
                  Text,
                  First + 1,
                  Last,
                  Fuel - 1,
                  Cut,
                  Left_Fuel);

            when Split               =>
               if Fragment_Path
                    (Code,
                     Code (Entry_State).Next_1,
                     Stop,
                     Text,
                     First,
                     Last,
                     Fuel - 1)
               then
                  Lemma_Path_Decompose
                    (Code,
                     Limit,
                     Base,
                     Code (Entry_State).Next_1,
                     Middle,
                     Stop,
                     Text,
                     First,
                     Last,
                     Fuel - 1,
                     Cut,
                     Left_Fuel);
               else
                  Lemma_Path_Decompose
                    (Code,
                     Limit,
                     Base,
                     Code (Entry_State).Next_2,
                     Middle,
                     Stop,
                     Text,
                     First,
                     Last,
                     Fuel - 1,
                     Cut,
                     Left_Fuel);
               end if;

            when At_Start | At_End   =>
               Lemma_Path_Decompose
                 (Code,
                  Limit,
                  Base,
                  Code (Entry_State).Next_1,
                  Middle,
                  Stop,
                  Text,
                  First,
                  Last,
                  Fuel - 1,
                  Cut,
                  Left_Fuel);

            when Dead | Accept_State =>
               Cut := First;
               Left_Fuel := 0;
         end case;
         Left_Fuel := Left_Fuel + 1;
      end if;
   end Lemma_Path_Decompose;

   function Leaf_Compiled
     (Nodes                          : Tree;
      N                              : Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id) return Boolean
   is (Next <= Base
       and then (case N.Kind is
                   when Empty_Node                         =>
                     Entry_State = Next,
                   when Bytes_Node | Start_Node | End_Node =>
                     Entry_State > Base
                     and then Entry_State <= Limit
                     and then Code (Entry_State).Next_1 = Next
                     and then (case N.Kind is
                                 when Bytes_Node =>
                                   Code (Entry_State).Op = Consume
                                   and Code (Entry_State).Bytes
                                       = Alphabet (Nodes, N),
                                 when Start_Node =>
                                   Code (Entry_State).Op = At_Start,
                                 when End_Node   =>
                                   Code (Entry_State).Op = At_End,
                                 when others     => False),
                   when others                             => False))
   with Ghost => Static;

   procedure Lemma_Leaf_Path
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and First <= Last
       and Last <= Text'Length
       and Fuel > 0
       and Leaf_Compiled
             (Nodes, Get (Nodes, Id), Code, Base, Limit, Next, Entry_State),
     Post  =>
       Matches (Nodes, Id, Text, First, Last)
       = Fragment_Path (Code, Entry_State, Next, Text, First, Last, Fuel)
   is
   begin
      null;
   end Lemma_Leaf_Path;

   --  Structural compilation certificates inspect only their own code
   --  interval. Existential boundaries retain the witnesses needed to compose
   --  child languages without defining semantics by calling the compiler.

   --  For a positive unbounded minimum, the first visit to the loop's
   --  body supplies the last mandatory copy. This keeps nested pluses
   --  from doubling the amount of generated code at each level.
   function Prefix_Copies (Low : Natural; Unlimited : Boolean) return Natural
   is (if Unlimited and then Low > 0 then Low - 1 else Low)
   with Inline;

   function Prefix_Copies (N : Node) return Natural
   is (Prefix_Copies (N.Low, N.Unlimited))
   with Inline;

   --  Count in Tail_Shape is the number of optional copies for a
   --  finite repetition. For an unbounded loop it is the required
   --  visit count at the loop entry, either zero or one.
   function Tail_Count
     (Low, High : Natural; Unlimited : Boolean) return Natural
   is (if Unlimited then Boolean'Pos (Low > 0) else High - Low)
   with Ghost => Static, Pre => Unlimited or else Low <= High;

   function Tail_Count (N : Node) return Natural
   is (Tail_Count (N.Low, N.High, N.Unlimited))
   with Ghost => Static, Pre => N.Unlimited or else N.Low <= N.High;

   function Compiled_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id) return Boolean
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(0), Decreases => Natural'(0));

   function Copies_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) return Boolean
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(1), Decreases => Count);

   function Optional_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) return Boolean
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(1), Decreases => Count);

   function Tail_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean) return Boolean
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(2), Decreases => Count);

   function Compiled_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id) return Boolean
   is (Base <= Limit
       and then Next <= Base
       and then Entry_State <= Limit
       and then (case Get (Nodes, Id).Kind is
                   when Empty_Node                         =>
                     Base = Limit and Entry_State = Next,
                   when Bytes_Node | Start_Node | End_Node =>
                     Base < Limit
                     and then Limit = Base + 1
                     and then Entry_State = Limit
                     and then Code (Limit).Next_1 = Next
                     and then (case Get (Nodes, Id).Kind is
                                 when Bytes_Node =>
                                   Code (Limit).Op = Consume
                                   and Code (Limit).Bytes
                                       = Alphabet (Nodes, Get (Nodes, Id)),
                                 when Start_Node => Code (Limit).Op = At_Start,
                                 when End_Node   => Code (Limit).Op = At_End,
                                 when others     => False),
                   when Concat_Node                        =>
                     (for some Cut in Base .. Limit =>
                        (for some Middle in 0 .. Cut =>
                           Compiled_Shape
                             (Nodes,
                              Get (Nodes, Id).Right,
                              Code,
                              Base,
                              Cut,
                              Next,
                              Middle)
                           and then Compiled_Shape
                                      (Nodes,
                                       Get (Nodes, Id).Left,
                                       Code,
                                       Cut,
                                       Limit,
                                       Middle,
                                       Entry_State))),
                   when Alt_Node                           =>
                     Base < Limit
                     and then Entry_State = Limit
                     and then Code (Limit).Op = Split
                     and then (for some Cut in Base .. Limit - 1 =>
                                 Compiled_Shape
                                   (Nodes,
                                    Get (Nodes, Id).Left,
                                    Code,
                                    Base,
                                    Cut,
                                    Next,
                                    Code (Limit).Next_1)
                                 and then Compiled_Shape
                                            (Nodes,
                                             Get (Nodes, Id).Right,
                                             Code,
                                             Cut,
                                             Limit - 1,
                                             Next,
                                             Code (Limit).Next_2)),
                   when Repeat_Node                        =>
                     (for some Cut in Base .. Limit =>
                        (for some Middle in 0 .. Cut =>
                           Tail_Shape
                             (Nodes,
                              Get (Nodes, Id).Left,
                              Code,
                              Base,
                              Cut,
                              Next,
                              Middle,
                              Tail_Count (Reduced (Nodes, Id)),
                              Reduced (Nodes, Id).Unlimited)
                           and then Copies_Shape
                                      (Nodes,
                                       Get (Nodes, Id).Left,
                                       Code,
                                       Cut,
                                       Limit,
                                       Middle,
                                       Entry_State,
                                       Prefix_Copies
                                         (Reduced (Nodes, Id)))))));

   function Copies_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) return Boolean
   is (Base <= Limit
       and then Next <= Base
       and then Entry_State <= Limit
       and then (if Count = 0
                 then Base = Limit and Entry_State = Next
                 else
                   (for some Cut in Base .. Limit =>
                      (for some Middle in 0 .. Cut =>
                         Copies_Shape
                           (Nodes,
                            Id,
                            Code,
                            Base,
                            Cut,
                            Next,
                            Middle,
                            Count - 1)
                         and then Compiled_Shape
                                    (Nodes,
                                     Id,
                                     Code,
                                     Cut,
                                     Limit,
                                     Middle,
                                     Entry_State)))));

   --  Every optional split either enters its own copy, or leaves the
   --  repetition entirely. After a copy, control passes to the next split
   --  (the last instruction of the shorter suffix) or to the continuation.
   function Optional_Entry (Base, Limit, Next : State_Id) return State_Id
   is (if Base = Limit then Next else Limit)
   with Ghost => Static;

   function Optional_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) return Boolean
   is (Base <= Limit
       and then Next <= Base
       and then Entry_State <= Limit
       and then (if Count = 0
                 then Base = Limit and Entry_State = Next
                 else
                   Base < Limit
                   and then Entry_State = Limit
                   and then Code (Limit).Op = Split
                   and then Code (Limit).Next_2 = Next
                   and then (for some Cut in Base .. Limit - 1 =>
                               Optional_Shape
                                 (Nodes,
                                  Id,
                                  Code,
                                  Base,
                                  Cut,
                                  Next,
                                  Optional_Entry (Base, Cut, Next),
                                  Count - 1)
                               and then Compiled_Shape
                                          (Nodes,
                                           Id,
                                           Code,
                                           Cut,
                                           Limit - 1,
                                           Optional_Entry (Base, Cut, Next),
                                           Code (Limit).Next_1))));

   function Tail_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean) return Boolean
   is (Base <= Limit
       and then Next <= Base
       and then Entry_State <= Limit
       and then (if Unlimited
                 then
                   Base < Limit
                   and then Count <= 1
                   and then Code (Base + 1).Op = Split
                   and then Code (Base + 1).Next_2 = Next
                   and then Entry_State
                            = (if Count = 0
                               then Base + 1
                               else Code (Base + 1).Next_1)
                   and then Compiled_Shape
                              (Nodes,
                               Id,
                               Code,
                               Base + 1,
                               Limit,
                               Base + 1,
                               Code (Base + 1).Next_1)
                 else
                   Optional_Shape
                     (Nodes,
                      Id,
                      Code,
                      Base,
                      Limit,
                      Next,
                      Entry_State,
                      Count)));

   procedure Reveal_Shape
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Compiled_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State),
     Post  =>
       (Base <= Limit
        and then Next <= Base
        and then Entry_State <= Limit
        and then (case Get (Nodes, Id).Kind is
                    when Empty_Node                         =>
                      Base = Limit and Entry_State = Next,
                    when Bytes_Node | Start_Node | End_Node =>
                      Base < Limit
                      and then Limit = Base + 1
                      and then Entry_State = Limit
                      and then Code (Limit).Next_1 = Next
                      and then (case Get (Nodes, Id).Kind is
                                  when Bytes_Node =>
                                    Code (Limit).Op = Consume
                                    and Code (Limit).Bytes
                                        = Alphabet (Nodes, Get (Nodes, Id)),
                                  when Start_Node =>
                                    Code (Limit).Op = At_Start,
                                  when End_Node   => Code (Limit).Op = At_End,
                                  when others     => False),
                    when Concat_Node                        =>
                      (for some Cut in Base .. Limit =>
                         (for some Middle in 0 .. Cut =>
                            Compiled_Shape
                              (Nodes,
                               Get (Nodes, Id).Right,
                               Code,
                               Base,
                               Cut,
                               Next,
                               Middle)
                            and then Compiled_Shape
                                       (Nodes,
                                        Get (Nodes, Id).Left,
                                        Code,
                                        Cut,
                                        Limit,
                                        Middle,
                                        Entry_State))),
                    when Alt_Node                           =>
                      Base < Limit
                      and then Entry_State = Limit
                      and then Code (Limit).Op = Split
                      and then (for some Cut in Base .. Limit - 1 =>
                                  Compiled_Shape
                                    (Nodes,
                                     Get (Nodes, Id).Left,
                                     Code,
                                     Base,
                                     Cut,
                                     Next,
                                     Code (Limit).Next_1)
                                  and then Compiled_Shape
                                             (Nodes,
                                              Get (Nodes, Id).Right,
                                              Code,
                                              Cut,
                                              Limit - 1,
                                              Next,
                                              Code (Limit).Next_2)),
                    when Repeat_Node                        =>
                      (for some Cut in Base .. Limit =>
                         (for some Middle in 0 .. Cut =>
                            Tail_Shape
                              (Nodes,
                               Get (Nodes, Id).Left,
                               Code,
                               Base,
                               Cut,
                               Next,
                               Middle,
                               Tail_Count (Reduced (Nodes, Id)),
                               Reduced (Nodes, Id).Unlimited)
                            and then Copies_Shape
                                       (Nodes,
                                        Get (Nodes, Id).Left,
                                        Code,
                                        Cut,
                                        Limit,
                                        Middle,
                                        Entry_State,
                                        Prefix_Copies
                                          (Reduced (Nodes, Id)))))))
   is
   begin
      null;
   end Reveal_Shape;

   procedure Reveal_Copies
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Copies_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count),
     Post  =>
       (Base <= Limit
        and then Next <= Base
        and then Entry_State <= Limit
        and then (if Count = 0
                  then Base = Limit and Entry_State = Next
                  else
                    (for some Cut in Base .. Limit =>
                       (for some Middle in 0 .. Cut =>
                          Copies_Shape
                            (Nodes,
                             Id,
                             Code,
                             Base,
                             Cut,
                             Next,
                             Middle,
                             Count - 1)
                          and then Compiled_Shape
                                     (Nodes,
                                      Id,
                                      Code,
                                      Cut,
                                      Limit,
                                      Middle,
                                      Entry_State)))))
   is
   begin
      null;
   end Reveal_Copies;

   procedure Lemma_Shape_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K))),
     Post               =>
       Compiled_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State)
       = Compiled_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => Natural'(0),
        Decreases => Natural'(2));

   procedure Lemma_Copies_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K))),
     Post               =>
       Copies_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count)
       = Copies_Shape
           (Nodes, Id, After, Base, Limit, Next, Entry_State, Count),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(1),
        Decreases => Count,
        Decreases => Natural'(2));

   procedure Lemma_Optional_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K))),
     Post               =>
       Optional_Shape
         (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count)
       = Optional_Shape
           (Nodes, Id, After, Base, Limit, Next, Entry_State, Count),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(1),
        Decreases => Count,
        Decreases => Natural'(2));

   procedure Lemma_Tail_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K))),
     Post               =>
       Tail_Shape
         (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count, Unlimited)
       = Tail_Shape
           (Nodes,
            Id,
            After,
            Base,
            Limit,
            Next,
            Entry_State,
            Count,
            Unlimited),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(2),
        Decreases => Count,
        Decreases => Natural'(2));

   procedure Lemma_Shape_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Compiled_Shape
                  (Nodes, Id, Before, Base, Limit, Next, Entry_State),
     Post               =>
       Compiled_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => Natural'(0),
        Decreases => Natural'(1));

   procedure Lemma_Copies_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Copies_Shape
                  (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count),
     Post               =>
       Copies_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State, Count),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(1),
        Decreases => Count,
        Decreases => Natural'(1));

   procedure Lemma_Optional_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Optional_Shape
                  (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count),
     Post               =>
       Optional_Shape
         (Nodes, Id, After, Base, Limit, Next, Entry_State, Count),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(1),
        Decreases => Count,
        Decreases => Natural'(1));

   procedure Lemma_Tail_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Tail_Shape
                  (Nodes,
                   Id,
                   Before,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   Count,
                   Unlimited),
     Post               =>
       Tail_Shape
         (Nodes, Id, After, Base, Limit, Next, Entry_State, Count, Unlimited),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(2),
        Decreases => Count,
        Decreases => Natural'(1));

   procedure Lemma_Copies_Join
     (Nodes                                       : Tree;
      Id                                          : Live_Node;
      Code                                        : Code_Array;
      Base, Cut, Limit, Next, Middle, Entry_State : State_Id;
      Count                                       : Positive)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Base <= Cut
       and then Cut <= Limit
       and then Next <= Base
       and then Middle <= Cut
       and then Entry_State <= Limit
       and then Copies_Shape
                  (Nodes, Id, Code, Base, Cut, Next, Middle, Count - 1)
       and then Compiled_Shape
                  (Nodes, Id, Code, Cut, Limit, Middle, Entry_State),
     Post  =>
       Copies_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count)
   is
   begin
      pragma
        Assert
          (for some M in 0 .. Cut =>
             Copies_Shape (Nodes, Id, Code, Base, Cut, Next, M, Count - 1)
             and then Compiled_Shape
                        (Nodes, Id, Code, Cut, Limit, M, Entry_State));
      pragma
        Assert_And_Cut
          (Tree_Valid (Nodes)
             and then Base <= Limit
             and then Next <= Base
             and then Entry_State <= Limit
             and then Count > 0
             and then (for some C in Base .. Limit =>
                         (for some M in 0 .. C =>
                            Copies_Shape
                              (Nodes, Id, Code, Base, C, Next, M, Count - 1)
                            and then Compiled_Shape
                                       (Nodes,
                                        Id,
                                        Code,
                                        C,
                                        Limit,
                                        M,
                                        Entry_State))));
   end Lemma_Copies_Join;

   procedure Lemma_Concat_Join
     (Nodes                                       : Tree;
      Id                                          : Live_Node;
      Code                                        : Code_Array;
      Base, Cut, Limit, Next, Middle, Entry_State : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Concat_Node
       and then Base <= Cut
       and then Cut <= Limit
       and then Next <= Base
       and then Middle <= Cut
       and then Entry_State <= Limit
       and then Compiled_Shape
                  (Nodes, Get (Nodes, Id).Right, Code, Base, Cut, Next, Middle)
       and then Compiled_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Cut,
                   Limit,
                   Middle,
                   Entry_State),
     Post  => Compiled_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State)
   is
   begin
      pragma
        Assert
          (for some M in 0 .. Cut =>
             Compiled_Shape
               (Nodes, Get (Nodes, Id).Right, Code, Base, Cut, Next, M)
             and then Compiled_Shape
                        (Nodes,
                         Get (Nodes, Id).Left,
                         Code,
                         Cut,
                         Limit,
                         M,
                         Entry_State));
   end Lemma_Concat_Join;

   --  The cut is known just after emitting the split. Establish the
   --  existential before the two branch environments go out of scope.
   procedure Lemma_Alt_Join
     (Nodes                  : Tree;
      Id                     : Live_Node;
      Code                   : Code_Array;
      Base, Cut, Limit, Next : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Alt_Node
       and then Base <= Cut
       and then Cut < Limit
       and then Next <= Base
       and then Code (Limit).Op = Split
       and then Compiled_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Cut,
                   Next,
                   Code (Limit).Next_1)
       and then Compiled_Shape
                  (Nodes,
                   Get (Nodes, Id).Right,
                   Code,
                   Cut,
                   Limit - 1,
                   Next,
                   Code (Limit).Next_2),
     Post  => Compiled_Shape (Nodes, Id, Code, Base, Limit, Next, Limit)
   is
   begin
      null;
   end Lemma_Alt_Join;

   procedure Lemma_Repeat_Join
     (Nodes                                       : Tree;
      Id                                          : Live_Node;
      Code                                        : Code_Array;
      Base, Cut, Limit, Next, Middle, Entry_State : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then Base <= Cut
       and then Cut <= Limit
       and then Next <= Base
       and then Middle <= Cut
       and then Entry_State <= Limit
       and then Tail_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Cut,
                   Next,
                   Middle,
                   Tail_Count (Reduced (Nodes, Id)),
                   Reduced (Nodes, Id).Unlimited)
       and then Copies_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Cut,
                   Limit,
                   Middle,
                   Entry_State,
                   Prefix_Copies (Reduced (Nodes, Id))),
     Post  => Compiled_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State)
   is
      --  The child certificates are only carried into the repetition case,
      --  never inspected, so their definitions are pruned here.
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Tail_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Copies_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Optional_Shape);
   begin
      pragma
        Assert
          (for some M in 0 .. Cut =>
             Tail_Shape
               (Nodes,
                Get (Nodes, Id).Left,
                Code,
                Base,
                Cut,
                Next,
                M,
                Tail_Count (Reduced (Nodes, Id)),
                Reduced (Nodes, Id).Unlimited)
             and then Copies_Shape
                        (Nodes,
                         Get (Nodes, Id).Left,
                         Code,
                         Cut,
                         Limit,
                         M,
                         Entry_State,
                         Prefix_Copies (Reduced (Nodes, Id))));
      --  Witness the outer cut with Cut, so that folding into the repetition
      --  certificate is a single instantiation rather than a search.
      pragma
        Assert
          (for some C in Base .. Limit =>
             (for some M in 0 .. C =>
                Tail_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   C,
                   Next,
                   M,
                   Tail_Count (Reduced (Nodes, Id)),
                   Reduced (Nodes, Id).Unlimited)
                and then Copies_Shape
                           (Nodes,
                            Get (Nodes, Id).Left,
                            Code,
                            C,
                            Limit,
                            M,
                            Entry_State,
                            Prefix_Copies (Reduced (Nodes, Id)))));
   end Lemma_Repeat_Join;

   --  Concatenation and repetition preservation are split out so that each
   --  can prune the shape definitions it only carries. The leaf and
   --  alternation cases below still need them unfolded, and information
   --  hiding is decided per verified entity, not per branch.
   procedure Lemma_Concat_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then Get (Nodes, Id).Kind = Concat_Node
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Compiled_Shape
                  (Nodes, Id, Before, Base, Limit, Next, Entry_State),
     Post               =>
       Compiled_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => Natural'(0),
        Decreases => Natural'(0))
   is
      --  This search reasons only about the certificates' quantifier structure:
      --  the witness comes from Reveal_Shape's postcondition and is consumed
      --  by the frame and join lemmas' contracts. Pruning the recursive
      --  definition keeps the nested existential from being re-instantiated
      --  under the enclosing universal invariant.
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Compiled_Shape);
   begin
      Reveal_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State);
      for Cut in Base .. Limit loop
         if (for some M in 0 .. Cut =>
               Compiled_Shape
                 (Nodes, Get (Nodes, Id).Right, Before, Base, Cut, Next, M)
               and then Compiled_Shape
                          (Nodes,
                           Get (Nodes, Id).Left,
                           Before,
                           Cut,
                           Limit,
                           M,
                           Entry_State))
         then
            for Middle in 0 .. Cut loop
               if Compiled_Shape
                    (Nodes,
                     Get (Nodes, Id).Right,
                     Before,
                     Base,
                     Cut,
                     Next,
                     Middle)
                 and then Compiled_Shape
                            (Nodes,
                             Get (Nodes, Id).Left,
                             Before,
                             Cut,
                             Limit,
                             Middle,
                             Entry_State)
               then
                  Lemma_Shape_Frame
                    (Nodes,
                     Get (Nodes, Id).Right,
                     Before,
                     After,
                     Base,
                     Cut,
                     Next,
                     Middle);
                  Lemma_Shape_Frame
                    (Nodes,
                     Get (Nodes, Id).Left,
                     Before,
                     After,
                     Cut,
                     Limit,
                     Middle,
                     Entry_State);
                  Lemma_Concat_Join
                    (Nodes,
                     Id,
                     After,
                     Base,
                     Cut,
                     Limit,
                     Next,
                     Middle,
                     Entry_State);
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all M in 0 .. Middle =>
                      not (Compiled_Shape
                             (Nodes,
                              Get (Nodes, Id).Right,
                              Before,
                              Base,
                              Cut,
                              Next,
                              M)
                           and then Compiled_Shape
                                      (Nodes,
                                       Get (Nodes, Id).Left,
                                       Before,
                                       Cut,
                                       Limit,
                                       M,
                                       Entry_State)));
            end loop;
            pragma Assert (False);
         end if;
         pragma
           Loop_Invariant
             (for some C in Base .. Limit =>
                (for some M in 0 .. C =>
                   Compiled_Shape
                     (Nodes, Get (Nodes, Id).Right, Before, Base, C, Next, M)
                   and then Compiled_Shape
                              (Nodes,
                               Get (Nodes, Id).Left,
                               Before,
                               C,
                               Limit,
                               M,
                               Entry_State)));
         --  Keep the negated witness in the same form as the guard.
         --  Each visited cut has no middle state joining the children.
         pragma
           Loop_Invariant
             (for all C in Base .. Cut =>
                not (for some M in 0 .. C =>
                       Compiled_Shape
                         (Nodes,
                          Get (Nodes, Id).Right,
                          Before,
                          Base,
                          C,
                          Next,
                          M)
                       and then Compiled_Shape
                                  (Nodes,
                                   Get (Nodes, Id).Left,
                                   Before,
                                   C,
                                   Limit,
                                   M,
                                   Entry_State)));
      end loop;
      pragma Assert (False);
   end Lemma_Concat_Preserve;

   procedure Lemma_Repeat_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Compiled_Shape
                  (Nodes, Id, Before, Base, Limit, Next, Entry_State),
     Post               =>
       Compiled_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => Natural'(0),
        Decreases => Natural'(0))
   is
      --  As for concatenation: the repetition certificates are carried, never
      --  unfolded, so their definitions are pruned here.
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Compiled_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Copies_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Optional_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Tail_Shape);
   begin
      Reveal_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State);
      for Cut in Base .. Limit loop
         if (for some M in 0 .. Cut =>
               Tail_Shape
                 (Nodes,
                  Get (Nodes, Id).Left,
                  Before,
                  Base,
                  Cut,
                  Next,
                  M,
                  Tail_Count (Reduced (Nodes, Id)),
                  Reduced (Nodes, Id).Unlimited)
               and then Copies_Shape
                          (Nodes,
                           Get (Nodes, Id).Left,
                           Before,
                           Cut,
                           Limit,
                           M,
                           Entry_State,
                           Prefix_Copies (Reduced (Nodes, Id))))
         then
            for Middle in 0 .. Cut loop
               if Tail_Shape
                    (Nodes,
                     Get (Nodes, Id).Left,
                     Before,
                     Base,
                     Cut,
                     Next,
                     Middle,
                     Tail_Count (Reduced (Nodes, Id)),
                     Reduced (Nodes, Id).Unlimited)
                 and then Copies_Shape
                            (Nodes,
                             Get (Nodes, Id).Left,
                             Before,
                             Cut,
                             Limit,
                             Middle,
                             Entry_State,
                             Prefix_Copies (Reduced (Nodes, Id)))
               then
                  Lemma_Tail_Frame
                    (Nodes,
                     Get (Nodes, Id).Left,
                     Before,
                     After,
                     Base,
                     Cut,
                     Next,
                     Middle,
                     Tail_Count (Reduced (Nodes, Id)),
                     Reduced (Nodes, Id).Unlimited);
                  Lemma_Copies_Frame
                    (Nodes,
                     Get (Nodes, Id).Left,
                     Before,
                     After,
                     Cut,
                     Limit,
                     Middle,
                     Entry_State,
                     Prefix_Copies (Reduced (Nodes, Id)));
                  Lemma_Repeat_Join
                    (Nodes,
                     Id,
                     After,
                     Base,
                     Cut,
                     Limit,
                     Next,
                     Middle,
                     Entry_State);
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all M in 0 .. Middle =>
                      not (Tail_Shape
                             (Nodes,
                              Get (Nodes, Id).Left,
                              Before,
                              Base,
                              Cut,
                              Next,
                              M,
                              Tail_Count (Reduced (Nodes, Id)),
                              Reduced (Nodes, Id).Unlimited)
                           and then Copies_Shape
                                      (Nodes,
                                       Get (Nodes, Id).Left,
                                       Before,
                                       Cut,
                                       Limit,
                                       M,
                                       Entry_State,
                                       Prefix_Copies (Reduced (Nodes, Id)))));
            end loop;
            pragma Assert (False);
         end if;
         pragma
           Loop_Invariant
             (for all C in Base .. Cut =>
                not (for some M in 0 .. C =>
                       Tail_Shape
                         (Nodes,
                          Get (Nodes, Id).Left,
                          Before,
                          Base,
                          C,
                          Next,
                          M,
                          Tail_Count (Reduced (Nodes, Id)),
                          Reduced (Nodes, Id).Unlimited)
                       and then Copies_Shape
                                  (Nodes,
                                   Get (Nodes, Id).Left,
                                   Before,
                                   C,
                                   Limit,
                                   M,
                                   Entry_State,
                                   Prefix_Copies (Reduced (Nodes, Id)))));
      end loop;
      pragma Assert (False);
   end Lemma_Repeat_Preserve;

   --  Alternation is split out for symmetry with the other compound cases:
   --  Lemma_Shape_Preserve is then a plain dispatch whose postcondition is
   --  each callee's, or a leaf certificate that depends only on the preserved
   --  instruction at Limit.
   procedure Lemma_Alt_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Base <= Limit
       and then Get (Nodes, Id).Kind = Alt_Node
       and then (for all K in 1 .. Limit =>
                   (if K > Base then Before (K) = After (K)))
       and then Compiled_Shape
                  (Nodes, Id, Before, Base, Limit, Next, Entry_State),
     Post               =>
       Compiled_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => Natural'(0),
        Decreases => Natural'(0))
   is
   begin
      Reveal_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State);
      for Cut in Base .. Limit - 1 loop
         if Compiled_Shape
              (Nodes,
               Get (Nodes, Id).Left,
               Before,
               Base,
               Cut,
               Next,
               Before (Limit).Next_1)
           and then Compiled_Shape
                      (Nodes,
                       Get (Nodes, Id).Right,
                       Before,
                       Cut,
                       Limit - 1,
                       Next,
                       Before (Limit).Next_2)
         then
            Lemma_Shape_Frame
              (Nodes,
               Get (Nodes, Id).Left,
               Before,
               After,
               Base,
               Cut,
               Next,
               Before (Limit).Next_1);
            Lemma_Shape_Frame
              (Nodes,
               Get (Nodes, Id).Right,
               Before,
               After,
               Cut,
               Limit - 1,
               Next,
               Before (Limit).Next_2);
            return;
         end if;
         pragma
           Loop_Invariant
             (for all C in Base .. Cut =>
                not (Compiled_Shape
                       (Nodes,
                        Get (Nodes, Id).Left,
                        Before,
                        Base,
                        C,
                        Next,
                        Before (Limit).Next_1)
                     and then Compiled_Shape
                                (Nodes,
                                 Get (Nodes, Id).Right,
                                 Before,
                                 C,
                                 Limit - 1,
                                 Next,
                                 Before (Limit).Next_2)));
      end loop;
      pragma Assert (False);
   end Lemma_Alt_Preserve;

   procedure Lemma_Shape_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id) is
   begin
      Reveal_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State);
      case Get (Nodes, Id).Kind is
         when Empty_Node | Bytes_Node | Start_Node | End_Node =>
            null;

         when Concat_Node                                     =>
            Lemma_Concat_Preserve
              (Nodes, Id, Before, After, Base, Limit, Next, Entry_State);

         when Alt_Node                                        =>
            Lemma_Alt_Preserve
              (Nodes, Id, Before, After, Base, Limit, Next, Entry_State);

         when Repeat_Node                                     =>
            Lemma_Repeat_Preserve
              (Nodes, Id, Before, After, Base, Limit, Next, Entry_State);

      end case;
   end Lemma_Shape_Preserve;

   procedure Lemma_Copies_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) is
   begin
      Reveal_Copies (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count);
      if Count > 0 then
         for Cut in Base .. Limit loop
            if (for some M in 0 .. Cut =>
                  Copies_Shape
                    (Nodes, Id, Before, Base, Cut, Next, M, Count - 1)
                  and then Compiled_Shape
                             (Nodes, Id, Before, Cut, Limit, M, Entry_State))
            then
               for Middle in 0 .. Cut loop
                  if Copies_Shape
                       (Nodes, Id, Before, Base, Cut, Next, Middle, Count - 1)
                    and then Compiled_Shape
                               (Nodes,
                                Id,
                                Before,
                                Cut,
                                Limit,
                                Middle,
                                Entry_State)
                  then
                     Lemma_Copies_Frame
                       (Nodes,
                        Id,
                        Before,
                        After,
                        Base,
                        Cut,
                        Next,
                        Middle,
                        Count - 1);
                     Lemma_Shape_Frame
                       (Nodes,
                        Id,
                        Before,
                        After,
                        Cut,
                        Limit,
                        Middle,
                        Entry_State);
                     Lemma_Copies_Join
                       (Nodes,
                        Id,
                        After,
                        Base,
                        Cut,
                        Limit,
                        Next,
                        Middle,
                        Entry_State,
                        Count);
                     return;
                  end if;
                  pragma
                    Loop_Invariant
                      (for all M in 0 .. Middle =>
                         not (Copies_Shape
                                (Nodes,
                                 Id,
                                 Before,
                                 Base,
                                 Cut,
                                 Next,
                                 M,
                                 Count - 1)
                              and then Compiled_Shape
                                         (Nodes,
                                          Id,
                                          Before,
                                          Cut,
                                          Limit,
                                          M,
                                          Entry_State)));
               end loop;
               pragma Assert (False);
            end if;
            pragma
              Loop_Invariant
                (for some C in Base .. Limit =>
                   (for some M in 0 .. C =>
                      Copies_Shape
                        (Nodes, Id, Before, Base, C, Next, M, Count - 1)
                      and then Compiled_Shape
                                 (Nodes,
                                  Id,
                                  Before,
                                  C,
                                  Limit,
                                  M,
                                  Entry_State)));
            pragma
              Loop_Invariant
                (for all C in Base .. Cut =>
                   not (for some M in 0 .. C =>
                          Copies_Shape
                            (Nodes, Id, Before, Base, C, Next, M, Count - 1)
                          and then Compiled_Shape
                                     (Nodes,
                                      Id,
                                      Before,
                                      C,
                                      Limit,
                                      M,
                                      Entry_State)));
         end loop;
         pragma Assert (False);

      end if;
   end Lemma_Copies_Preserve;

   procedure Optional_Parts
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Positive;
      Cut, Middle                    : out State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Optional_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count),
     Post  =>
       Cut in Base .. Limit - 1
       and then Middle = Optional_Entry (Base, Cut, Next)
       and then Middle <= Cut
       and then Optional_Shape
                  (Nodes, Id, Code, Base, Cut, Next, Middle, Count - 1)
       and then Compiled_Shape
                  (Nodes,
                   Id,
                   Code,
                   Cut,
                   Limit - 1,
                   Middle,
                   Code (Limit).Next_1)
   is
   begin
      for C in Base .. Limit - 1 loop
         if Optional_Shape
              (Nodes,
               Id,
               Code,
               Base,
               C,
               Next,
               Optional_Entry (Base, C, Next),
               Count - 1)
           and then Compiled_Shape
                      (Nodes,
                       Id,
                       Code,
                       C,
                       Limit - 1,
                       Optional_Entry (Base, C, Next),
                       Code (Limit).Next_1)
         then
            Cut := C;
            Middle := Optional_Entry (Base, C, Next);
            return;
         end if;
         pragma
           Loop_Invariant
             (for all K in Base .. C =>
                not (Optional_Shape
                       (Nodes,
                        Id,
                        Code,
                        Base,
                        K,
                        Next,
                        Optional_Entry (Base, K, Next),
                        Count - 1)
                     and then Compiled_Shape
                                (Nodes,
                                 Id,
                                 Code,
                                 K,
                                 Limit - 1,
                                 Optional_Entry (Base, K, Next),
                                 Code (Limit).Next_1)));
      end loop;
      Cut := 0;
      Middle := 0;
      pragma Assert (False);
   end Optional_Parts;

   procedure Lemma_Optional_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   is
      Cut, Middle : State_Id;
   begin
      if Count > 0 then
         Optional_Parts
           (Nodes,
            Id,
            Before,
            Base,
            Limit,
            Next,
            Entry_State,
            Count,
            Cut,
            Middle);
         Lemma_Optional_Frame
           (Nodes, Id, Before, After, Base, Cut, Next, Middle, Count - 1);
         Lemma_Shape_Frame
           (Nodes,
            Id,
            Before,
            After,
            Cut,
            Limit - 1,
            Middle,
            Before (Limit).Next_1);
      end if;
   end Lemma_Optional_Preserve;

   procedure Lemma_Tail_Preserve
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean) is
   begin
      if Unlimited then
         Lemma_Shape_Frame
           (Nodes,
            Id,
            Before,
            After,
            Base + 1,
            Limit,
            Base + 1,
            Before (Base + 1).Next_1);
      else
         Lemma_Optional_Frame
           (Nodes, Id, Before, After, Base, Limit, Next, Entry_State, Count);
      end if;
   end Lemma_Tail_Preserve;

   procedure Lemma_Shape_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id) is
   begin
      if Compiled_Shape (Nodes, Id, Before, Base, Limit, Next, Entry_State)
      then
         Lemma_Shape_Preserve
           (Nodes, Id, Before, After, Base, Limit, Next, Entry_State);
      elsif Compiled_Shape (Nodes, Id, After, Base, Limit, Next, Entry_State)
      then
         Lemma_Shape_Preserve
           (Nodes,
            Id,
            Before      => After,
            After       => Before,
            Base        => Base,
            Limit       => Limit,
            Next        => Next,
            Entry_State => Entry_State);
      end if;
   end Lemma_Shape_Frame;

   procedure Lemma_Copies_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) is
   begin
      if Copies_Shape
           (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count)
      then
         Lemma_Copies_Preserve
           (Nodes, Id, Before, After, Base, Limit, Next, Entry_State, Count);
      elsif Copies_Shape
              (Nodes, Id, After, Base, Limit, Next, Entry_State, Count)
      then
         Lemma_Copies_Preserve
           (Nodes,
            Id,
            Before      => After,
            After       => Before,
            Base        => Base,
            Limit       => Limit,
            Next        => Next,
            Entry_State => Entry_State,
            Count       => Count);
      end if;
   end Lemma_Copies_Frame;

   procedure Lemma_Optional_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural) is
   begin
      if Optional_Shape
           (Nodes, Id, Before, Base, Limit, Next, Entry_State, Count)
      then
         Lemma_Optional_Preserve
           (Nodes, Id, Before, After, Base, Limit, Next, Entry_State, Count);
      elsif Optional_Shape
              (Nodes, Id, After, Base, Limit, Next, Entry_State, Count)
      then
         Lemma_Optional_Preserve
           (Nodes,
            Id,
            Before      => After,
            After       => Before,
            Base        => Base,
            Limit       => Limit,
            Next        => Next,
            Entry_State => Entry_State,
            Count       => Count);
      end if;
   end Lemma_Optional_Frame;

   procedure Lemma_Tail_Frame
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Before, After                  : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean) is
   begin
      if Tail_Shape
           (Nodes,
            Id,
            Before,
            Base,
            Limit,
            Next,
            Entry_State,
            Count,
            Unlimited)
      then
         Lemma_Tail_Preserve
           (Nodes,
            Id,
            Before,
            After,
            Base,
            Limit,
            Next,
            Entry_State,
            Count,
            Unlimited);
      elsif Tail_Shape
              (Nodes,
               Id,
               After,
               Base,
               Limit,
               Next,
               Entry_State,
               Count,
               Unlimited)
      then
         Lemma_Tail_Preserve
           (Nodes,
            Id,
            Before      => After,
            After       => Before,
            Base        => Base,
            Limit       => Limit,
            Next        => Next,
            Entry_State => Entry_State,
            Count       => Count,
            Unlimited   => Unlimited);
      end if;
   end Lemma_Tail_Frame;

   --  Extract construction witnesses once, before reasoning about paths.
   procedure Shape_Parts
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Cut, Middle                    : out State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind in Concat_Node | Alt_Node | Repeat_Node
       and then Compiled_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State),
     Post  =>
       Cut in Base .. Limit
       and then Middle <= Cut
       and then (case Get (Nodes, Id).Kind is
                   when Concat_Node =>
                     Compiled_Shape
                       (Nodes,
                        Get (Nodes, Id).Right,
                        Code,
                        Base,
                        Cut,
                        Next,
                        Middle)
                     and then Compiled_Shape
                                (Nodes,
                                 Get (Nodes, Id).Left,
                                 Code,
                                 Cut,
                                 Limit,
                                 Middle,
                                 Entry_State),
                   when Alt_Node    =>
                     Cut < Limit
                     and then Compiled_Shape
                                (Nodes,
                                 Get (Nodes, Id).Left,
                                 Code,
                                 Base,
                                 Cut,
                                 Next,
                                 Code (Limit).Next_1)
                     and then Compiled_Shape
                                (Nodes,
                                 Get (Nodes, Id).Right,
                                 Code,
                                 Cut,
                                 Limit - 1,
                                 Next,
                                 Code (Limit).Next_2),
                   when Repeat_Node =>
                     Tail_Shape
                       (Nodes,
                        Get (Nodes, Id).Left,
                        Code,
                        Base,
                        Cut,
                        Next,
                        Middle,
                        Tail_Count (Reduced (Nodes, Id)),
                        Reduced (Nodes, Id).Unlimited)
                     and then Copies_Shape
                                (Nodes,
                                 Get (Nodes, Id).Left,
                                 Code,
                                 Cut,
                                 Limit,
                                 Middle,
                                 Entry_State,
                                 Prefix_Copies (Reduced (Nodes, Id))),
                   when others      => False)
   is
      --  These searches reason only about the shape certificates' quantifier
      --  structure: the witnesses come from Reveal_Shape's postcondition and
      --  are consumed by the frame and join lemmas' contracts. Pruning the
      --  recursive definitions keeps the nested existentials from being
      --  re-instantiated under each enclosing universal.
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Compiled_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Copies_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Optional_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Tail_Shape);
   begin
      Reveal_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State);
      case Get (Nodes, Id).Kind is
         when Concat_Node =>
            for C in Base .. Limit loop
               if (for some M in 0 .. C =>
                     Compiled_Shape
                       (Nodes, Get (Nodes, Id).Right, Code, Base, C, Next, M)
                     and then Compiled_Shape
                                (Nodes,
                                 Get (Nodes, Id).Left,
                                 Code,
                                 C,
                                 Limit,
                                 M,
                                 Entry_State))
               then
                  for M in 0 .. C loop
                     if Compiled_Shape
                          (Nodes,
                           Get (Nodes, Id).Right,
                           Code,
                           Base,
                           C,
                           Next,
                           M)
                       and then Compiled_Shape
                                  (Nodes,
                                   Get (Nodes, Id).Left,
                                   Code,
                                   C,
                                   Limit,
                                   M,
                                   Entry_State)
                     then
                        Cut := C;
                        Middle := M;
                        return;
                     end if;
                     pragma
                       Loop_Invariant
                         (for all J in 0 .. M =>
                            not (Compiled_Shape
                                   (Nodes,
                                    Get (Nodes, Id).Right,
                                    Code,
                                    Base,
                                    C,
                                    Next,
                                    J)
                                 and then Compiled_Shape
                                            (Nodes,
                                             Get (Nodes, Id).Left,
                                             Code,
                                             C,
                                             Limit,
                                             J,
                                             Entry_State)));
                  end loop;
                  pragma Assert (False);
               end if;
               pragma
                 Loop_Invariant
                   (for all K in Base .. C =>
                      not (for some M in 0 .. K =>
                             Compiled_Shape
                               (Nodes,
                                Get (Nodes, Id).Right,
                                Code,
                                Base,
                                K,
                                Next,
                                M)
                             and then Compiled_Shape
                                        (Nodes,
                                         Get (Nodes, Id).Left,
                                         Code,
                                         K,
                                         Limit,
                                         M,
                                         Entry_State)));
            end loop;
            pragma Assert (False);

         when Repeat_Node =>
            for C in Base .. Limit loop
               if (for some M in 0 .. C =>
                     Tail_Shape
                       (Nodes,
                        Get (Nodes, Id).Left,
                        Code,
                        Base,
                        C,
                        Next,
                        M,
                        Tail_Count (Reduced (Nodes, Id)),
                        Reduced (Nodes, Id).Unlimited)
                     and then Copies_Shape
                                (Nodes,
                                 Get (Nodes, Id).Left,
                                 Code,
                                 C,
                                 Limit,
                                 M,
                                 Entry_State,
                                 Prefix_Copies (Reduced (Nodes, Id))))
               then
                  for M in 0 .. C loop
                     if Tail_Shape
                          (Nodes,
                           Get (Nodes, Id).Left,
                           Code,
                           Base,
                           C,
                           Next,
                           M,
                           Tail_Count (Reduced (Nodes, Id)),
                           Reduced (Nodes, Id).Unlimited)
                       and then Copies_Shape
                                  (Nodes,
                                   Get (Nodes, Id).Left,
                                   Code,
                                   C,
                                   Limit,
                                   M,
                                   Entry_State,
                                   Prefix_Copies (Reduced (Nodes, Id)))
                     then
                        Cut := C;
                        Middle := M;
                        return;
                     end if;
                     pragma
                       Loop_Invariant
                         (for all J in 0 .. M =>
                            not (Tail_Shape
                                   (Nodes,
                                    Get (Nodes, Id).Left,
                                    Code,
                                    Base,
                                    C,
                                    Next,
                                    J,
                                    Tail_Count (Reduced (Nodes, Id)),
                                    Reduced (Nodes, Id).Unlimited)
                                 and then Copies_Shape
                                            (Nodes,
                                             Get (Nodes, Id).Left,
                                             Code,
                                             C,
                                             Limit,
                                             J,
                                             Entry_State,
                                             Prefix_Copies
                                               (Reduced (Nodes, Id)))));
                  end loop;
                  pragma Assert (False);
               end if;
               pragma
                 Loop_Invariant
                   (for all K in Base .. C =>
                      not (for some M in 0 .. K =>
                             Tail_Shape
                               (Nodes,
                                Get (Nodes, Id).Left,
                                Code,
                                Base,
                                K,
                                Next,
                                M,
                                Tail_Count (Reduced (Nodes, Id)),
                                Reduced (Nodes, Id).Unlimited)
                             and then Copies_Shape
                                        (Nodes,
                                         Get (Nodes, Id).Left,
                                         Code,
                                         K,
                                         Limit,
                                         M,
                                         Entry_State,
                                         Prefix_Copies
                                           (Reduced (Nodes, Id)))));
            end loop;
            pragma Assert (False);

         when Alt_Node    =>
            for C in Base .. Limit - 1 loop
               if Compiled_Shape
                    (Nodes,
                     Get (Nodes, Id).Left,
                     Code,
                     Base,
                     C,
                     Next,
                     Code (Limit).Next_1)
                 and then Compiled_Shape
                            (Nodes,
                             Get (Nodes, Id).Right,
                             Code,
                             C,
                             Limit - 1,
                             Next,
                             Code (Limit).Next_2)
               then
                  Cut := C;
                  Middle := 0;
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all K in Base .. C =>
                      not (Compiled_Shape
                             (Nodes,
                              Get (Nodes, Id).Left,
                              Code,
                              Base,
                              K,
                              Next,
                              Code (Limit).Next_1)
                           and then Compiled_Shape
                                      (Nodes,
                                       Get (Nodes, Id).Right,
                                       Code,
                                       K,
                                       Limit - 1,
                                       Next,
                                       Code (Limit).Next_2)));
            end loop;
            pragma Assert (False);

         when others      =>
            null;
      end case;
      Cut := 0;
      Middle := 0;
      pragma Assert (False);
   end Shape_Parts;

   procedure Copies_Parts
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Positive;
      Cut, Middle                    : out State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Copies_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count),
     Post  =>
       Cut in Base .. Limit
       and then Middle <= Cut
       and then Copies_Shape
                  (Nodes, Id, Code, Base, Cut, Next, Middle, Count - 1)
       and then Compiled_Shape
                  (Nodes, Id, Code, Cut, Limit, Middle, Entry_State)
   is
      --  These searches reason only about the shape certificates' quantifier
      --  structure: the witnesses come from Reveal_Shape's postcondition and
      --  are consumed by the frame and join lemmas' contracts. Pruning the
      --  recursive definitions keeps the nested existentials from being
      --  re-instantiated under each enclosing universal.
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Compiled_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Copies_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Optional_Shape);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Tail_Shape);
   begin
      Reveal_Copies (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count);
      for C in Base .. Limit loop
         if (for some M in 0 .. C =>
               Copies_Shape (Nodes, Id, Code, Base, C, Next, M, Count - 1)
               and then Compiled_Shape
                          (Nodes, Id, Code, C, Limit, M, Entry_State))
         then
            for M in 0 .. C loop
               if Copies_Shape (Nodes, Id, Code, Base, C, Next, M, Count - 1)
                 and then Compiled_Shape
                            (Nodes, Id, Code, C, Limit, M, Entry_State)
               then
                  Cut := C;
                  Middle := M;
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all J in 0 .. M =>
                      not (Copies_Shape
                             (Nodes, Id, Code, Base, C, Next, J, Count - 1)
                           and then Compiled_Shape
                                      (Nodes,
                                       Id,
                                       Code,
                                       C,
                                       Limit,
                                       J,
                                       Entry_State)));
            end loop;
            pragma Assert (False);
         end if;
         pragma
           Loop_Invariant
             (for all K in Base .. C =>
                not (for some M in 0 .. K =>
                       Copies_Shape
                         (Nodes, Id, Code, Base, K, Next, M, Count - 1)
                       and then Compiled_Shape
                                  (Nodes,
                                   Id,
                                   Code,
                                   K,
                                   Limit,
                                   M,
                                   Entry_State)));
      end loop;
      Cut := 0;
      Middle := 0;
      pragma Assert (False);
   end Copies_Parts;

   procedure Lemma_Shape_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Compiled_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State),
     Post               =>
       (Entry_State = Next or (Entry_State > Base and Entry_State <= Limit))
       and then Closed_Interval (Code, Base, Limit, Next),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(0), Decreases => Natural'(0));

   procedure Lemma_Copies_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Copies_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count),
     Post               =>
       (Entry_State = Next or (Entry_State > Base and Entry_State <= Limit))
       and then Closed_Interval (Code, Base, Limit, Next),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(1), Decreases => Count);

   procedure Lemma_Optional_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Optional_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count),
     Post               =>
       (Entry_State = Next or (Entry_State > Base and Entry_State <= Limit))
       and then Closed_Interval (Code, Base, Limit, Next),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(1), Decreases => Count);

   procedure Lemma_Tail_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Tail_Shape
                  (Nodes,
                   Id,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   Count,
                   Unlimited),
     Post               =>
       (Entry_State = Next or (Entry_State > Base and Entry_State <= Limit))
       and then Closed_Interval (Code, Base, Limit, Next),
     Subprogram_Variant =>
       (Decreases => Id, Decreases => Natural'(2), Decreases => Count);

   procedure Lemma_Shape_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id)
   is
      Cut, Middle : State_Id := 0;
      N           : constant Node := Reduced (Nodes, Id);
   begin
      Reveal_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State);
      if N.Kind in Concat_Node | Alt_Node | Repeat_Node then
         Shape_Parts
           (Nodes, Id, Code, Base, Limit, Next, Entry_State, Cut, Middle);
      end if;
      case N.Kind is
         when Concat_Node =>
            Lemma_Shape_Closed (Nodes, N.Right, Code, Base, Cut, Next, Middle);
            Lemma_Shape_Closed
              (Nodes, N.Left, Code, Cut, Limit, Middle, Entry_State);

         when Alt_Node    =>
            Lemma_Shape_Closed
              (Nodes, N.Left, Code, Base, Cut, Next, Code (Limit).Next_1);
            Lemma_Shape_Closed
              (Nodes,
               N.Right,
               Code,
               Cut,
               Limit - 1,
               Next,
               Code (Limit).Next_2);

         when Repeat_Node =>
            Lemma_Tail_Closed
              (Nodes,
               N.Left,
               Code,
               Base,
               Cut,
               Next,
               Middle,
               Tail_Count (N),
               N.Unlimited);
            Lemma_Copies_Closed
              (Nodes,
               N.Left,
               Code,
               Cut,
               Limit,
               Middle,
               Entry_State,
               Prefix_Copies (N));

         when others      =>
            null;
      end case;
   end Lemma_Shape_Closed;

   procedure Lemma_Copies_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   is
      Cut, Middle : State_Id := 0;
   begin
      if Count > 0 then
         Copies_Parts
           (Nodes,
            Id,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            Count,
            Cut,
            Middle);
         Lemma_Copies_Closed
           (Nodes, Id, Code, Base, Cut, Next, Middle, Count - 1);
         Lemma_Shape_Closed (Nodes, Id, Code, Cut, Limit, Middle, Entry_State);
      end if;
   end Lemma_Copies_Closed;

   procedure Lemma_Optional_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural)
   is
      Cut, Middle : State_Id;
   begin
      if Count > 0 then
         Optional_Parts
           (Nodes,
            Id,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            Count,
            Cut,
            Middle);
         Lemma_Optional_Closed
           (Nodes, Id, Code, Base, Cut, Next, Middle, Count - 1);
         Lemma_Shape_Closed
           (Nodes, Id, Code, Cut, Limit - 1, Middle, Code (Limit).Next_1);
      end if;
   end Lemma_Optional_Closed;

   procedure Lemma_Tail_Closed
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Count                          : Natural;
      Unlimited                      : Boolean) is
   begin
      if Unlimited then
         Lemma_Shape_Closed
           (Nodes,
            Id,
            Code,
            Base + 1,
            Limit,
            Base + 1,
            Code (Base + 1).Next_1);
      else
         Lemma_Optional_Closed
           (Nodes, Id, Code, Base, Limit, Next, Entry_State, Count);
      end if;
   end Lemma_Tail_Closed;

   procedure Lemma_Shape_Sound
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Compiled_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State)
       and then First <= Last
       and then Last <= Text'Length
       and then Fragment_Path
                  (Code, Entry_State, Next, Text, First, Last, Fuel),
     Post               => Matches (Nodes, Id, Text, First, Last),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(3),
        Decreases => Natural'(0),
        Decreases => Fuel);

   --  Mandatory copies followed by their optional or unbounded suffix.
   procedure Lemma_Copies_Tail_Sound
     (Nodes                                           : Tree;
      Id                                              : Live_Node;
      Code                                            : Code_Array;
      Tail_Base, Base, Limit, Stop, Next, Entry_State : State_Id;
      Count, High                                     : Natural;
      Unlimited                                       : Boolean;
      Text                                            : String;
      First, Last                                     : Natural;
      Fuel                                            : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then Count <= Max_Repetition
       and then High <= Max_Repetition
       and then (Unlimited or Count <= High)
       and then Tail_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Tail_Base,
                   Base,
                   Stop,
                   Next,
                   Tail_Count (Count, High, Unlimited),
                   Unlimited)
       and then Copies_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   Prefix_Copies (Count, Unlimited))
       and then First <= Last
       and then Last <= Text'Length
       and then Fragment_Path
                  (Code, Entry_State, Stop, Text, First, Last, Fuel),
     Post               =>
       Repeated_Matches (Nodes, Id, Text, First, Last, Count, High, Unlimited),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(2),
        Decreases => Count,
        Decreases => Fuel);

   procedure Lemma_Tail_Sound
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Unlimited                      : Boolean;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then High <= Max_Repetition
       and then Tail_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   (if Unlimited then 0 else High),
                   Unlimited)
       and then First <= Last
       and then Last <= Text'Length
       and then Fragment_Path
                  (Code, Entry_State, Next, Text, First, Last, Fuel),
     Post               =>
       Repeated_Matches (Nodes, Id, Text, First, Last, 0, High, Unlimited),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(1),
        Decreases => High,
        Decreases => Fuel);

   procedure Lemma_Optional_Sound
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then High <= Max_Repetition
       and then Optional_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   High)
       and then First <= Last
       and then Last <= Text'Length
       and then Fragment_Path
                  (Code, Entry_State, Next, Text, First, Last, Fuel),
     Post               =>
       Repeated_Matches (Nodes, Id, Text, First, Last, 0, High, False),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => High,
        Decreases => Fuel);

   procedure Lemma_Shape_Sound
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   is
      Cut, Middle : State_Id := 0;
      Position    : Natural;
      Prefix_Fuel : Big_Integer;
      N           : constant Node := Reduced (Nodes, Id);
   begin
      Reveal_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State);
      if N.Kind in Concat_Node | Alt_Node | Repeat_Node then
         Shape_Parts
           (Nodes, Id, Code, Base, Limit, Next, Entry_State, Cut, Middle);
      end if;
      case N.Kind is
         when Concat_Node =>
            Lemma_Shape_Closed
              (Nodes, N.Left, Code, Cut, Limit, Middle, Entry_State);
            Lemma_Path_Decompose
              (Code,
               Limit,
               Cut,
               Entry_State,
               Middle,
               Next,
               Text,
               First,
               Last,
               Fuel,
               Position,
               Prefix_Fuel);
            Lemma_Shape_Sound
              (Nodes,
               N.Left,
               Code,
               Cut,
               Limit,
               Middle,
               Entry_State,
               Text,
               First,
               Position,
               Prefix_Fuel);
            Lemma_Shape_Sound
              (Nodes,
               N.Right,
               Code,
               Base,
               Cut,
               Next,
               Middle,
               Text,
               Position,
               Last,
               Fuel - Prefix_Fuel);

         when Alt_Node    =>
            if Fragment_Path
                 (Code, Code (Limit).Next_1, Next, Text, First, Last, Fuel - 1)
            then
               Lemma_Shape_Sound
                 (Nodes,
                  N.Left,
                  Code,
                  Base,
                  Cut,
                  Next,
                  Code (Limit).Next_1,
                  Text,
                  First,
                  Last,
                  Fuel - 1);
            else
               Lemma_Shape_Sound
                 (Nodes,
                  N.Right,
                  Code,
                  Cut,
                  Limit - 1,
                  Next,
                  Code (Limit).Next_2,
                  Text,
                  First,
                  Last,
                  Fuel - 1);
            end if;

         when Repeat_Node =>
            Lemma_Copies_Tail_Sound
              (Nodes,
               Id,
               Code,
               Base,
               Cut,
               Limit,
               Next,
               Middle,
               Entry_State,
               N.Low,
               N.High,
               N.Unlimited,
               Text,
               First,
               Last,
               Fuel);
            Lemma_Reduced (Nodes, Id, Text, First, Last);

         when others      =>
            if Fuel > 0 then
               Lemma_Leaf_Path
                 (Nodes,
                  Id,
                  Code,
                  Base,
                  Limit,
                  Next,
                  Entry_State,
                  Text,
                  First,
                  Last,
                  Fuel);
            end if;
      end case;
   end Lemma_Shape_Sound;

   procedure Lemma_Copies_Tail_Sound
     (Nodes                                           : Tree;
      Id                                              : Live_Node;
      Code                                            : Code_Array;
      Tail_Base, Base, Limit, Stop, Next, Entry_State : State_Id;
      Count, High                                     : Natural;
      Unlimited                                       : Boolean;
      Text                                            : String;
      First, Last                                     : Natural;
      Fuel                                            : Path_Steps)
   is
      Cut, Middle : State_Id := 0;
      Position    : Natural;
      Prefix_Fuel : Big_Integer;
   begin
      if Count = 0 then
         Lemma_Tail_Sound
           (Nodes,
            Id,
            Code,
            Tail_Base,
            Base,
            Stop,
            Next,
            High,
            Unlimited,
            Text,
            First,
            Last,
            Fuel);
      else
         if Unlimited and then Count = 1 then
            --  Enter the body directly and return to the loop split.
            Cut := Tail_Base + 1;
            Middle := Cut;
            pragma
              Assert (Limit = Base and then Entry_State = Code (Cut).Next_1);
         else
            Copies_Parts
              (Nodes,
               Get (Nodes, Id).Left,
               Code,
               Base,
               Limit,
               Next,
               Entry_State,
               Prefix_Copies (Count, Unlimited),
               Cut,
               Middle);
         end if;
         Lemma_Shape_Closed
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Cut,
            Limit,
            Middle,
            Entry_State);
         Lemma_Path_Decompose
           (Code,
            Limit,
            Cut,
            Entry_State,
            Middle,
            Stop,
            Text,
            First,
            Last,
            Fuel,
            Position,
            Prefix_Fuel);
         Lemma_Shape_Sound
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Cut,
            Limit,
            Middle,
            Entry_State,
            Text,
            First,
            Position,
            Prefix_Fuel);
         if Unlimited and then Count = 1 then
            Lemma_Tail_Sound
              (Nodes,
               Id,
               Code,
               Tail_Base,
               Base,
               Stop,
               Middle,
               High,
               Unlimited,
               Text,
               Position,
               Last,
               Fuel - Prefix_Fuel);
         else
            Lemma_Copies_Tail_Sound
              (Nodes,
               Id,
               Code,
               Tail_Base,
               Base,
               Cut,
               Stop,
               Next,
               Middle,
               Count - 1,
               (if Unlimited then High else High - 1),
               Unlimited,
               Text,
               Position,
               Last,
               Fuel - Prefix_Fuel);
         end if;
      end if;
   end Lemma_Copies_Tail_Sound;

   procedure Lemma_Tail_Sound
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Unlimited                      : Boolean;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   is
      Position    : Natural;
      Prefix_Fuel : Big_Integer;
   begin
      if not Unlimited then
         Lemma_Optional_Sound
           (Nodes,
            Id,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            High,
            Text,
            First,
            Last,
            Fuel);
      elsif First /= Last then
         --  The exit branch cannot consume this nonempty span.
         Lemma_Shape_Closed
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Entry_State,
            Limit,
            Entry_State,
            Code (Entry_State).Next_1);
         Lemma_Path_Decompose
           (Code,
            Limit,
            Entry_State,
            Code (Entry_State).Next_1,
            Entry_State,
            Next,
            Text,
            First,
            Last,
            Fuel - 1,
            Position,
            Prefix_Fuel);
         Lemma_Shape_Sound
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Entry_State,
            Limit,
            Entry_State,
            Code (Entry_State).Next_1,
            Text,
            First,
            Position,
            Prefix_Fuel);
         Lemma_Tail_Sound
           (Nodes,
            Id,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            High,
            Unlimited,
            Text,
            Position,
            Last,
            Fuel - 1 - Prefix_Fuel);
      --  If the body was empty, the suffix already proves the goal.
      --  Otherwise Position is the advancing witness required by the model.
      end if;
   end Lemma_Tail_Sound;

   procedure Lemma_Optional_Sound
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : Path_Steps)
   is
      Cut, Middle : State_Id;
      Position    : Natural;
      Prefix_Fuel : Big_Integer;
   begin
      if First /= Last then
         Optional_Parts
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            High,
            Cut,
            Middle);
         Lemma_Shape_Closed
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Cut,
            Limit - 1,
            Middle,
            Code (Limit).Next_1);
         Lemma_Path_Decompose
           (Code,
            Limit - 1,
            Cut,
            Code (Limit).Next_1,
            Middle,
            Next,
            Text,
            First,
            Last,
            Fuel - 1,
            Position,
            Prefix_Fuel);
         Lemma_Shape_Sound
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Cut,
            Limit - 1,
            Middle,
            Code (Limit).Next_1,
            Text,
            First,
            Position,
            Prefix_Fuel);
         Lemma_Optional_Sound
           (Nodes,
            Id,
            Code,
            Base,
            Cut,
            Next,
            Middle,
            High - 1,
            Text,
            Position,
            Last,
            Fuel - 1 - Prefix_Fuel);
      end if;
   end Lemma_Optional_Sound;

   procedure Lemma_Shape_Complete
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : out Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Compiled_Shape
                  (Nodes, Id, Code, Base, Limit, Next, Entry_State)
       and then First <= Last
       and then Last <= Text'Length
       and then Matches (Nodes, Id, Text, First, Last),
     Post               =>
       Fragment_Path (Code, Entry_State, Next, Text, First, Last, Fuel),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(3),
        Decreases => Natural'(0),
        Decreases => Last - First);

   procedure Lemma_Copies_Tail_Complete
     (Nodes                                           : Tree;
      Id                                              : Live_Node;
      Code                                            : Code_Array;
      Tail_Base, Base, Limit, Stop, Next, Entry_State : State_Id;
      Count, High                                     : Natural;
      Unlimited                                       : Boolean;
      Text                                            : String;
      First, Last                                     : Natural;
      Fuel                                            : out Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then Count <= Max_Repetition
       and then High <= Max_Repetition
       and then (Unlimited or Count <= High)
       and then Tail_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Tail_Base,
                   Base,
                   Stop,
                   Next,
                   Tail_Count (Count, High, Unlimited),
                   Unlimited)
       and then Copies_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   Prefix_Copies (Count, Unlimited))
       and then First <= Last
       and then Last <= Text'Length
       and then Repeated_Matches
                  (Nodes, Id, Text, First, Last, Count, High, Unlimited),
     Post               =>
       Fragment_Path (Code, Entry_State, Stop, Text, First, Last, Fuel),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(2),
        Decreases => Count,
        Decreases => Last - First);

   procedure Lemma_Tail_Complete
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Unlimited                      : Boolean;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : out Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then High <= Max_Repetition
       and then Tail_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   (if Unlimited then 0 else High),
                   Unlimited)
       and then First <= Last
       and then Last <= Text'Length
       and then Repeated_Matches
                  (Nodes, Id, Text, First, Last, 0, High, Unlimited),
     Post               =>
       Fragment_Path (Code, Entry_State, Next, Text, First, Last, Fuel),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(1),
        Decreases => High,
        Decreases => Last - First);

   procedure Lemma_Optional_Complete
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : out Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then High <= Max_Repetition
       and then Optional_Shape
                  (Nodes,
                   Get (Nodes, Id).Left,
                   Code,
                   Base,
                   Limit,
                   Next,
                   Entry_State,
                   High)
       and then First <= Last
       and then Last <= Text'Length
       and then Repeated_Matches
                  (Nodes, Id, Text, First, Last, 0, High, False),
     Post               =>
       Fragment_Path (Code, Entry_State, Next, Text, First, Last, Fuel),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(0),
        Decreases => High,
        Decreases => Last - First);

   procedure Lemma_Shape_Complete
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : out Path_Steps)
   is
      Cut, Middle           : State_Id := 0;
      Left_Fuel, Right_Fuel : Big_Integer;
      N                     : constant Node := Reduced (Nodes, Id);
   begin
      Reveal_Shape (Nodes, Id, Code, Base, Limit, Next, Entry_State);
      if N.Kind in Concat_Node | Alt_Node | Repeat_Node then
         Shape_Parts
           (Nodes, Id, Code, Base, Limit, Next, Entry_State, Cut, Middle);
      end if;
      case N.Kind is
         when Concat_Node =>
            for M in First .. Last loop
               if Matches (Nodes, N.Left, Text, First, M)
                 and then Matches (Nodes, N.Right, Text, M, Last)
               then
                  Lemma_Shape_Complete
                    (Nodes,
                     N.Left,
                     Code,
                     Cut,
                     Limit,
                     Middle,
                     Entry_State,
                     Text,
                     First,
                     M,
                     Left_Fuel);
                  Lemma_Shape_Complete
                    (Nodes,
                     N.Right,
                     Code,
                     Base,
                     Cut,
                     Next,
                     Middle,
                     Text,
                     M,
                     Last,
                     Right_Fuel);
                  Lemma_Shape_Closed
                    (Nodes, N.Left, Code, Cut, Limit, Middle, Entry_State);
                  Lemma_Path_Compose
                    (Code,
                     Limit,
                     Cut,
                     Entry_State,
                     Middle,
                     Next,
                     Text,
                     First,
                     M,
                     Last,
                     Left_Fuel,
                     Right_Fuel);
                  Fuel := Left_Fuel + Right_Fuel;
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all K in First .. M =>
                      not (Matches (Nodes, N.Left, Text, First, K)
                           and then Matches (Nodes, N.Right, Text, K, Last)));
            end loop;
            Fuel := 0;
            pragma Assert (False);

         when Alt_Node    =>
            if Matches (Nodes, N.Left, Text, First, Last) then
               Lemma_Shape_Complete
                 (Nodes,
                  N.Left,
                  Code,
                  Base,
                  Cut,
                  Next,
                  Code (Limit).Next_1,
                  Text,
                  First,
                  Last,
                  Left_Fuel);
            else
               Lemma_Shape_Complete
                 (Nodes,
                  N.Right,
                  Code,
                  Cut,
                  Limit - 1,
                  Next,
                  Code (Limit).Next_2,
                  Text,
                  First,
                  Last,
                  Left_Fuel);
            end if;
            Fuel := Left_Fuel + 1;

         when Repeat_Node =>
            Lemma_Reduced (Nodes, Id, Text, First, Last);
            Lemma_Copies_Tail_Complete
              (Nodes,
               Id,
               Code,
               Base,
               Cut,
               Limit,
               Next,
               Middle,
               Entry_State,
               N.Low,
               N.High,
               N.Unlimited,
               Text,
               First,
               Last,
               Fuel);

         when Empty_Node  =>
            Fuel := 0;

         when others      =>
            Fuel := 1;
      end case;
   end Lemma_Shape_Complete;

   procedure Lemma_Copies_Tail_Complete
     (Nodes                                           : Tree;
      Id                                              : Live_Node;
      Code                                            : Code_Array;
      Tail_Base, Base, Limit, Stop, Next, Entry_State : State_Id;
      Count, High                                     : Natural;
      Unlimited                                       : Boolean;
      Text                                            : String;
      First, Last                                     : Natural;
      Fuel                                            : out Path_Steps)
   is
      Cut, Middle           : State_Id;
      Position              : Natural;
      Left_Fuel, Right_Fuel : Big_Integer;
   begin
      if Count = 0 then
         Lemma_Tail_Complete
           (Nodes,
            Id,
            Code,
            Tail_Base,
            Base,
            Stop,
            Next,
            High,
            Unlimited,
            Text,
            First,
            Last,
            Fuel);
      else
         if Unlimited and then Count = 1 then
            --  Enter the body directly and return to the loop split.
            Cut := Tail_Base + 1;
            Middle := Cut;
            pragma
              Assert (Limit = Base and then Entry_State = Code (Cut).Next_1);
         else
            Copies_Parts
              (Nodes,
               Get (Nodes, Id).Left,
               Code,
               Base,
               Limit,
               Next,
               Entry_State,
               Prefix_Copies (Count, Unlimited),
               Cut,
               Middle);
         end if;
         Repetition_Middle
           (Nodes, Id, Text, First, Last, Count, High, Unlimited, Position);
         Lemma_Shape_Complete
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Cut,
            Limit,
            Middle,
            Entry_State,
            Text,
            First,
            Position,
            Left_Fuel);
         if Unlimited and then Count = 1 then
            Lemma_Tail_Complete
              (Nodes,
               Id,
               Code,
               Tail_Base,
               Base,
               Stop,
               Middle,
               High,
               Unlimited,
               Text,
               Position,
               Last,
               Right_Fuel);
         else
            Lemma_Copies_Tail_Complete
              (Nodes,
               Id,
               Code,
               Tail_Base,
               Base,
               Cut,
               Stop,
               Next,
               Middle,
               Count - 1,
               (if Unlimited then High else High - 1),
               Unlimited,
               Text,
               Position,
               Last,
               Right_Fuel);
         end if;
         Lemma_Shape_Closed
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Cut,
            Limit,
            Middle,
            Entry_State);
         Lemma_Path_Compose
           (Code,
            Limit,
            Cut,
            Entry_State,
            Middle,
            Stop,
            Text,
            First,
            Position,
            Last,
            Left_Fuel,
            Right_Fuel);
         Fuel := Left_Fuel + Right_Fuel;
      end if;
   end Lemma_Copies_Tail_Complete;

   procedure Lemma_Tail_Complete
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Unlimited                      : Boolean;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : out Path_Steps)
   is
      Position              : Natural;
      Left_Fuel, Right_Fuel : Big_Integer;
   begin
      if not Unlimited then
         Lemma_Optional_Complete
           (Nodes,
            Id,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            High,
            Text,
            First,
            Last,
            Fuel);
      elsif First = Last then
         Fuel := 1;
      else
         Repetition_Middle
           (Nodes, Id, Text, First, Last, 0, High, Unlimited, Position);
         Lemma_Shape_Complete
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Entry_State,
            Limit,
            Entry_State,
            Code (Entry_State).Next_1,
            Text,
            First,
            Position,
            Left_Fuel);
         Lemma_Tail_Complete
           (Nodes,
            Id,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            High,
            Unlimited,
            Text,
            Position,
            Last,
            Right_Fuel);
         Lemma_Shape_Closed
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Entry_State,
            Limit,
            Entry_State,
            Code (Entry_State).Next_1);
         Lemma_Path_Compose
           (Code,
            Limit,
            Entry_State,
            Code (Entry_State).Next_1,
            Entry_State,
            Next,
            Text,
            First,
            Position,
            Last,
            Left_Fuel,
            Right_Fuel);
         Fuel := Left_Fuel + Right_Fuel + 1;
      end if;
   end Lemma_Tail_Complete;

   procedure Lemma_Optional_Complete
     (Nodes                          : Tree;
      Id                             : Live_Node;
      Code                           : Code_Array;
      Base, Limit, Next, Entry_State : State_Id;
      High                           : Natural;
      Text                           : String;
      First, Last                    : Natural;
      Fuel                           : out Path_Steps)
   is
      Cut, Middle           : State_Id;
      Position              : Natural;
      Left_Fuel, Right_Fuel : Big_Integer;
   begin
      if High = 0 then
         Fuel := 0;
      else
         Optional_Parts
           (Nodes,
            Get (Nodes, Id).Left,
            Code,
            Base,
            Limit,
            Next,
            Entry_State,
            High,
            Cut,
            Middle);
         if First = Last then
            Fuel := 1;
         else
            Repetition_Middle
              (Nodes, Id, Text, First, Last, 0, High, False, Position);
            Lemma_Shape_Complete
              (Nodes,
               Get (Nodes, Id).Left,
               Code,
               Cut,
               Limit - 1,
               Middle,
               Code (Limit).Next_1,
               Text,
               First,
               Position,
               Left_Fuel);
            Lemma_Optional_Complete
              (Nodes,
               Id,
               Code,
               Base,
               Cut,
               Next,
               Middle,
               High - 1,
               Text,
               Position,
               Last,
               Right_Fuel);
            Lemma_Shape_Closed
              (Nodes,
               Get (Nodes, Id).Left,
               Code,
               Cut,
               Limit - 1,
               Middle,
               Code (Limit).Next_1);
            Lemma_Path_Compose
              (Code,
               Limit - 1,
               Cut,
               Code (Limit).Next_1,
               Middle,
               Next,
               Text,
               First,
               Position,
               Last,
               Left_Fuel,
               Right_Fuel);
            Fuel := Left_Fuel + Right_Fuel + 1;
         end if;
      end if;
   end Lemma_Optional_Complete;
   function Tree_Compiled
     (Nodes : Tree; Root : Live_Node; Self : Program) return Boolean
   is (Self.Count in 1 .. Self.Capacity
       and then Self.Code (1).Op = Accept_State
       and then Compiled_Shape
                  (Nodes,
                   Root,
                   Image (Self.Code, Self.Classes),
                   1,
                   Self.Count,
                   1,
                   Self.Start));

   function Starts_Literal (Self : Program; Id : State_Id) return Boolean
   is (Id /= 0
       and then Self.Code (Id).Op = Consume
       and then Self.Code (Id).Arg <= 255)
   with Inline, Pre => (Static => Id <= Self.Capacity);

   function Wildcard (Arg : Operand) return Boolean
   is (Arg > Last_Mask
       and then Lower (Arg) = Character'First
       and then Upper (Arg) = Character'Last)
   with Inline;

   --  Every path from Start to acceptance crosses K if every state
   --  above K is non-accepting and has no edge below K.
   function Mandatory_Entry (Self : Program; K : State_Id) return Boolean
   is (Self.Count <= Self.Capacity
       and then K in 2 .. Self.Start
       and then Self.Start <= Self.Count
       and then Self.Code (1).Op = Accept_State
       and then Self.Code (K).Op in Consume | Split
       and then (for all Id in 1 .. Self.Count =>
                   (if Id > K
                    then
                      Self.Code (Id).Op in Consume | Split | At_Start | At_End
                      and then Self.Code (Id).Next_1.Id in K .. Self.Count
                      and then (if Self.Code (Id).Op = Split
                                then
                                  Next_2 (Self.Code (Id))
                                  in K .. Self.Count))));

   function Mandatory_Test (Self : Program; K : State_Id) return Boolean
   is (Mandatory_Entry (Self, K) and then Self.Code (K).Op = Consume);

   function Wildcard_Loop (Self : Program; I : Live_State) return Boolean
   is (declare
         Test : constant State_Id := Self.Code (I).Next_1.Id;
       begin
         Test /= 0
         and then Self.Code (Test).Op = Consume
         and then Self.Code (Test).Next_1.Id = I
         and then Wildcard (Self.Code (Test).Arg))
   with Inline, Pre => (Static => Links_Valid (Self) and then I <= Self.Count);

   --  Find a mandatory byte test after a choice. Keep the lowest target
   --  seen so far and prefer an adjacent pair. Validate the chosen cut
   --  once, so even a program with many alternatives takes linear time.
   function Find_Key (Self : Program) return State_Id
   with
     Pre  => (Static => Links_Valid (Self)),
     Post =>
       (Static =>
          Find_Key'Result = 0 or else Mandatory_Test (Self, Find_Key'Result))
   is
      Lowest    : State_Id := Self.Start;
      Candidate : State_Id := 0;
      Branch    : Boolean := False;
   begin
      if Self.Final.Id = 3 then
         return 0;
      end if;
      --  Include state 1 in the index subtype even for a one-state
      --  instance. The accepting state itself cannot be a key.
      for I in reverse 1 .. Self.Count loop
         exit when I = 1;
         if Self.Code (I).Op = Split then
            --  Forced_End can scan directly for a final byte after
            --  a wildcard loop. A key would repeat the same search.
            if not Branch
              and then Self.Final.Id /= 0
              and then Next_2 (Self.Code (I)) = Self.Final.Id
              and then Wildcard_Loop (Self, I)
            then
               return 0;
            end if;
            Branch := True;
            Lowest := State_Id'Min (Lowest, Next_2 (Self.Code (I)));
         elsif Branch and then I <= Lowest and then Starts_Literal (Self, I)
         then
            Candidate := I;
            exit when Starts_Literal (Self, Self.Code (I).Next_1.Id);
         elsif Branch
           and then I <= Lowest
           and then Candidate = 0
           and then Self.Code (I).Op = Consume
           and then Self.Start in 1 .. Self.Count
           and then Self.Code (Self.Start).Op /= At_Start
           and then Self.Code (I).Next_1.Id in 2 .. I - 1
           and then Self.Code (Self.Code (I).Next_1.Id).Op = Split
         then
            Candidate := I;
         end if;
         Lowest := State_Id'Min (Lowest, Self.Code (I).Next_1.Id);
      end loop;
      return
        (if Candidate /= 0 and then Mandatory_Test (Self, Candidate)
         then Candidate
         else 0);
   end Find_Key;

   --  A final byte test is compulsory only if no edge from the rest
   --  of the program can bypass it. With a trailing $ this also filters
   --  substring searches. Otherwise it only applies to whole matches.
   function Required_Final (Self : Program; K : State_Id) return Boolean
   is (K in 2 .. 3
       and then Mandatory_Test (Self, K)
       and then (if K = 3
                 then
                   Self.Code (2).Op = At_End
                   and then Self.Code (2).Next_1.Id = 1)
       and then Self.Code (K).Next_1.Id = K - 1);

   function Find_Final (Self : Program) return State_Id
   with
     Global => null,
     Post   =>
       (Static =>
          Find_Final'Result = 0
          or else Required_Final (Self, Find_Final'Result))
   is
   begin
      for K in 1 .. Natural'Min (Self.Count, 3) loop
         if Required_Final (Self, K) then
            return K;
         end if;
      end loop;
      return 0;
   end Find_Final;

   function Find_Block (Self : Program) return Repeat_Block
   with
     Pre  => (Static => Links_Valid (Self)),
     Post =>
       (Static =>
          Find_Block'Result.Head = 0
          or else Valid_Block (Self, Find_Block'Result));

   procedure Clear_Code (Code : out Code_Storage)
   with Global => null, Always_Terminates
   is
   begin
      --  As in the component default, this aggregate lets GNAT clear the
      --  entire array at once, including when Capacity is Max_States.
      Code := [others => Empty_Cell];
   end Clear_Code;

   procedure Invalidate (Self : out Program) is
   begin
      Self.Valid := False;
      Self.Plan := (others => <>);
      Self.Start := 0;
      Self.Count := 0;
      Clear_Code (Self.Code);
      Self.Classes := [others => Empty_Bytes];
      Self.Block := (others => 0);
      Self.Final := (Id => 0);
      Self.Key := (Id => 0);
      Self.Restart := (Id => 0);
   end Invalidate;

   --  A bounded tail emits one split and one copy for each optional
   --  repetition. An unbounded tail emits just one such pair, with a loop.
   subtype Tail_Size is
     Long_Long_Integer range 0 .. Max_Repetition * (Size_Bound'Last + 1);

   --  The compiler constructs a tail of optional copies first,
   --  then prepends the mandatory copies. The two loops use the
   --  same formulas at each intermediate count. Bound the arithmetic
   --  here, independently of the tree and instruction storage.
   subtype Copy_Count is Natural range 0 .. Max_Repetition;

   function Optional_Slots
     (Copies : Copy_Count; Child : Size_Bound) return Tail_Size
   is (Long_Long_Integer (Copies) * (Child + 1))
   with Inline;

   function Prefix_Slots
     (Tail : Tail_Size; Copies : Copy_Count; Child : Size_Bound)
      return Long_Long_Integer
   is (Tail + Long_Long_Integer (Copies) * Child)
   with Inline;

   --  A recursive call only needs the bounds of a repetition. Read
   --  child links directly and keep the byte set out of each frame.
   --  Prevent inlining the projection of Reduced for the same reason.
   type Repeat_Bounds is record
      Low, High : Natural range 0 .. Max_Repetition;
      Unlimited : Boolean;
   end record
   with Pack, Alignment => 4;

   function Bounds_Of (N : Node) return Repeat_Bounds
   is ((N.Low, N.High, N.Unlimited))
   with Inline;

   function Effective_Bounds
     (Nodes : Tree; Id : Live_Node) return Repeat_Bounds
   is (Bounds_Of (Reduced (Nodes, Id)))
   with No_Inline, Pre => (Static => Tree_Valid (Nodes));

   function Tail_Slots (N : Repeat_Bounds; Child : Size_Bound) return Tail_Size
   is (Optional_Slots ((if N.Unlimited then 1 else N.High - N.Low), Child))
   with Pre => (Static => N.Unlimited or else N.Low <= N.High);

   function Tail_Slots (N : Node; Child : Size_Bound) return Tail_Size
   is (Tail_Slots (Bounds_Of (N), Child))
   with Ghost => Static, Pre => N.Unlimited or else N.Low <= N.High;

   function Repeat_Slots
     (N : Repeat_Bounds; Child : Size_Bound) return Long_Long_Integer
   is (Prefix_Slots
         (Tail_Slots (N, Child), Prefix_Copies (N.Low, N.Unlimited), Child))
   with Pre => (Static => N.Unlimited or else N.Low <= N.High);

   function Slots (Nodes : Tree; Root : Live_Node) return Size_Bound
   is (declare
         Kind : constant Node_Kind := Kind_Of (Nodes, Root);
       begin
         Long_Long_Integer'Min
           (Size_Bound'Last,
            (case Kind is
               when Empty_Node                         => 0,
               when Bytes_Node | Start_Node | End_Node => 1,
               when Concat_Node | Alt_Node             =>
                 (Slots (Nodes, Nodes.Data (Root).Left)
                  + Slots (Nodes, Nodes.Data (Root).Right))
                 + (if Kind = Alt_Node then 1 else 0),
               when Repeat_Node                        =>
                 Repeat_Slots
                   (Effective_Bounds (Nodes, Root),
                    Slots (Nodes, Nodes.Data (Root).Left)))));

   --  On success Result.Count advances by exactly the predicted amount.
   --  If an emission runs out of space, that amount exceeds the available
   --  slots. The independent expansion budget may interrupt either case.
   function Size_Correct
     (Status                : Compile_Status;
      Base, Count, Capacity : State_Id;
      Needed                : Long_Long_Integer) return Boolean
   is (case Status is
         when Success     =>
           Long_Long_Integer (Count) - Long_Long_Integer (Base) = Needed,
         when State_Limit =>
           Long_Long_Integer (Capacity) - Long_Long_Integer (Base) < Needed,
         when others      => True)
   with Ghost => Static;

   --  Slots saturates at Max_States. One slot is reserved for
   --  acceptance, so saturation can neither hide a shortage nor
   --  change the exact count on success.
   procedure Lemma_Repeat_Size
     (Nodes                 : Tree;
      Id                    : Live_Node;
      Status                : Compile_Status;
      Base, Count, Capacity : State_Id)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then Base > 0
       and then (declare
                   N     : constant Node := Reduced (Nodes, Id);
                   Child : constant Size_Bound := Slots (Nodes, N.Left);
                 begin
                   Size_Correct
                     (Status,
                      Base,
                      Count,
                      Capacity,
                      Prefix_Slots
                        (Tail_Slots (N, Child), Prefix_Copies (N), Child))),
     Post  => Size_Correct (Status, Base, Count, Capacity, Slots (Nodes, Id))
   is
      N      : constant Node := Reduced (Nodes, Id);
      Child  : constant Size_Bound := Slots (Nodes, N.Left);
      Needed : constant Long_Long_Integer :=
        Repeat_Slots (Bounds_Of (N), Child);
   begin
      pragma Assert (Kind_Of (Nodes, Id) = Repeat_Node);
      pragma Assert (Nodes.Data (Id).Left = N.Left);
      pragma Assert (Effective_Bounds (Nodes, Id) = Bounds_Of (N));
      pragma
        Assert
          (Slots (Nodes, Id)
             = Long_Long_Integer'Min (Size_Bound'Last, Needed));
   end Lemma_Repeat_Size;

   --  One visit to the repetition, its optional copies (one loop body
   --  for an unbounded tail), then Mandatory of the required copies.
   subtype Repeat_Cost is
     Positive range 1 .. 1 + (Max_Repetition + 1) * Work_Count'Last;
   function Optional_Work
     (Copies : Copy_Count; Child : Work_Count) return Repeat_Cost
   is (1 + Copies * Child)
   with Ghost => Static;

   function Repeat_Work
     (N : Node; Child : Work_Count; Mandatory : Natural) return Repeat_Cost
   is (Optional_Work ((if N.Unlimited then 1 else N.High - N.Low), Child)
       + Mandatory * Child)
   with
     Ghost => Static,
     Pre   =>
       (N.Unlimited or else N.Low <= N.High) and then Mandatory <= N.Low;

   function Expansions_Needed
     (Nodes : Tree; Root : Live_Node) return Work_Count
   is (declare
         N : constant Node := Reduced (Nodes, Root);
       begin
         1
         + Natural'Min
             (Max_Expansions,
              (case N.Kind is
                 when Concat_Node | Alt_Node =>
                   Expansions_Needed (Nodes, N.Left)
                   + Expansions_Needed (Nodes, N.Right),
                 when Repeat_Node            =>
                   Repeat_Work
                     (N, Expansions_Needed (Nodes, N.Left), Prefix_Copies (N))
                   - 1,
                 when others                 => 0)));

   function Work_Correct
     (Status : Compile_Status; Before, After, Needed : Natural) return Boolean
   is (case Status is
         when Success         => After - Before = Needed,
         when Expansion_Limit => Max_Expansions - Before < Needed,
         when others          => True)
   with Ghost => Static;

   --  Only the instruction buffer changes as fragments are assembled.
   --  The class table and its mapping from syntax nodes are read-only.
   procedure Generate
     (Nodes        : Tree;
      Root         : Live_Node;
      Keys         : Operands;
      Classes      : Class_Array;
      Cells        : in out Code_Storage;
      Count, Start : out State_Id;
      Status       : out Compile_Status)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       (Static =>
          Cells'First = 1
          and then Cells'Last in Live_State
          and then Tree_Valid (Nodes)
          and then Correct_Operands (Nodes, Keys, Classes, Root)),
     Post   =>
       (Static =>
          Links_Valid (Cells, Count)
          and then Status in Success | State_Limit | Expansion_Limit
          and then Size_Correct
                     (Status, 1, Count, Cells'Last, Slots (Nodes, Root))
          and then (if Status = Expansion_Limit
                    then Expansions_Needed (Nodes, Root) > Max_Expansions)
          and then (if Status = Success
                    then Expansions_Needed (Nodes, Root) <= Max_Expansions)
          and then (if Status = Success
                    then
                      Start in 1 .. Count
                      and then Cells (1).Op = Accept_State
                      and then Compiled_Shape
                                 (Nodes,
                                  Root,
                                  Image (Cells, Classes),
                                  1,
                                  Count,
                                  1,
                                  Start)))
   is
      Expansions : Natural range 0 .. Max_Expansions := 0;
      --  Preserving each encoded cell also preserves the meaning
      --  of that instruction under the fixed table of byte classes.
      function Preserved
        (Before, After : Code_Storage; Last : State_Id) return Boolean
      is (for all K in 1 .. Last => After (K) = Before (K))
      with
        Ghost => Static,
        Pre   =>
          Before'First = 1
          and then After'First = 1
          and then Last <= Before'Last
          and then Last <= After'Last,
        Post  =>
          (if Preserved'Result
           then
             (for all K in 1 .. Last =>
                Image (After, Classes) (K) = Image (Before, Classes) (K)));

      procedure Emit
        (Op : Opcode; A, B : State_Id; Id : out State_Id; Key : Operand := 0)
      with
        Always_Terminates,
        Pre  => Links_Valid (Cells, Count) and A <= Count and B <= Count,
        Post =>
          (if Status'Old /= Success then Status = Status'Old)
          and (if Status'Old = Success
               then Status in Success | State_Limit | Expansion_Limit)
          and Links_Valid (Cells, Count)
          and Count >= Count'Old
          and Id <= Count
          and (if Status = Success then Id > 0)
          and (if Status'Old = Success
               then
                 (Status = State_Limit) = (Count'Old = Cells'Last)
                 and Status /= Expansion_Limit)
      is
         pragma
           Postcondition
             (Static =>
                Preserved (Cells'Old, Cells, Count'Old)
                and (if Id /= 0 then Id > Count'Old)
                and (if Status = Success
                     then
                       Id = Count
                       and Count = Count'Old + 1
                       and Cells (Id) = Encode (Op, A, B, Key)));
      begin
         Id := 0;
         if Status /= Success then
            return;
         end if;
         if Count = Cells'Last then
            Status := State_Limit;
            return;
         end if;
         Count := Count + 1;
         Cells (Count) := Encode (Op, A, B, Key);
         Id := Count;
      end Emit;

      procedure Build
        (Id : Live_Node; Next : State_Id; Entry_State : out State_Id)
      with
        Always_Terminates,
        Subprogram_Variant => (Decreases => Id),
        Pre                =>
          Links_Valid (Cells, Count) and Count > 0 and Next <= Count,
        Post               =>
          (if Status'Old /= Success then Status = Status'Old)
          and then (if Status'Old = Success
                    then Status in Success | State_Limit | Expansion_Limit)
          and then Links_Valid (Cells, Count)
          and then Count >= Count'Old
          and then Entry_State <= Count
          and then (if Status = Success and Next > 0 then Entry_State > 0)
      is
         pragma
           Precondition
             (Static =>
                Tree_Valid (Nodes)
                and then Id <= Root
                and then Correct_Operands (Nodes, Keys, Classes, Root));
         pragma
           Postcondition
             (Static =>
                (if Status'Old = Success
                 then
                   Size_Correct
                     (Status, Count'Old, Count, Cells'Last, Slots (Nodes, Id))
                   and then Work_Correct
                              (Status,
                               Expansions'Old,
                               Expansions,
                               Expansions_Needed (Nodes, Id)))
                and Preserved (Cells'Old, Cells, Count'Old)
                and (if Status = Success
                     then
                       (Entry_State = Next or Entry_State > Count'Old)
                       and Closed_Interval
                             (Image (Cells, Classes), Count'Old, Count, Next)
                       and Compiled_Shape
                             (Nodes,
                              Id,
                              Image (Cells, Classes),
                              Count'Old,
                              Count,
                              Next,
                              Entry_State)
                       and (if Get (Nodes, Id).Kind in Empty_Node .. End_Node
                            then
                              Leaf_Compiled
                                (Nodes,
                                 Get (Nodes, Id),
                                 Image (Cells, Classes),
                                 Count'Old,
                                 Count,
                                 Next,
                                 Entry_State))));
         Base               : constant State_Id := Count
         with Ghost => Static;
         Initial            : constant Natural := Expansions
         with Ghost => Static;
         A, B, S            : State_Id;
         N                  : constant Node := Reduced (Nodes, Id)
         with Ghost => Static;
         Bounds             : Repeat_Bounds;
         Optional, Required : Copy_Count;
      begin
         Entry_State := 0;
         if Status /= Success then
            return;
         end if;
         if Expansions = Max_Expansions then
            Status := Expansion_Limit;
            return;
         end if;
         Expansions := Expansions + 1;
         pragma Assert (Static => N.Kind = Kind_Of (Nodes, Id));
         case Kind_Of (Nodes, Id) is
            when Empty_Node  =>
               Entry_State := Next;

            when Bytes_Node  =>
               Emit (Consume, Next, 0, Entry_State, Keys (Id).Value);

            when Start_Node  =>
               Emit (At_Start, Next, 0, Entry_State);

            when End_Node    =>
               Emit (At_End, Next, 0, Entry_State);

            when Concat_Node =>
               Build (Nodes.Data (Id).Right, Next, A);
               declare
                  Cut        : constant State_Id := Count
                  with Ghost => Static;
                  Right_Code : constant Code_Array := Image (Cells, Classes)
                  with Ghost => Static;
               begin
                  Build (Nodes.Data (Id).Left, A, Entry_State);
                  if Status = Success then
                     Lemma_Shape_Frame
                       (Nodes,
                        N.Right,
                        Right_Code,
                        Image (Cells, Classes),
                        Base,
                        Cut,
                        Next,
                        A);
                     Lemma_Concat_Join
                       (Nodes,
                        Id,
                        Image (Cells, Classes),
                        Base,
                        Cut,
                        Count,
                        Next,
                        A,
                        Entry_State);
                  end if;
               end;

            when Alt_Node    =>
               Build (Nodes.Data (Id).Left, Next, A);
               declare
                  Cut       : constant State_Id := Count
                  with Ghost => Static;
                  Left_Code : constant Code_Array := Image (Cells, Classes)
                  with Ghost => Static;
               begin
                  Build (Nodes.Data (Id).Right, Next, B);
                  declare
                     Right_Last : constant State_Id := Count
                     with Ghost => Static;
                     Right_Code : constant Code_Array := Image (Cells, Classes)
                     with Ghost => Static;
                  begin
                     Emit (Split, A, B, Entry_State);
                     if Status = Success then
                        Lemma_Shape_Frame
                          (Nodes,
                           N.Left,
                           Left_Code,
                           Image (Cells, Classes),
                           Base,
                           Cut,
                           Next,
                           A);
                        Lemma_Shape_Frame
                          (Nodes,
                           N.Right,
                           Right_Code,
                           Image (Cells, Classes),
                           Cut,
                           Right_Last,
                           Next,
                           B);
                        Lemma_Alt_Join
                          (Nodes,
                           Id,
                           Image (Cells, Classes),
                           Base,
                           Cut,
                           Count,
                           Next);
                     end if;
                  end;
               end;

            when Repeat_Node =>
               A := Next;
               Bounds := Effective_Bounds (Nodes, Id);
               Required := Prefix_Copies (Bounds.Low, Bounds.Unlimited);
               pragma Assert (Static => Bounds = Bounds_Of (N));
               pragma Assert (Static => Required = Prefix_Copies (N));
               if Bounds.Unlimited then
                  Emit (Split, 0, Next, S);
                  Build (Nodes.Data (Id).Left, S, B);
                  declare
                     Body_Code : constant Code_Array := Image (Cells, Classes)
                     with Ghost => Static;
                  begin
                     if S /= 0 then
                        Cells (S).Next_1.Id := B;
                     end if;
                     if Status = Success then
                        Lemma_Shape_Frame
                          (Nodes,
                           N.Left,
                           Body_Code,
                           Image (Cells, Classes),
                           S,
                           Count,
                           S,
                           B);
                     end if;
                  end;
                  A := (if Bounds.Low > 0 then B else S);
                  pragma Assert (Static => N.Unlimited);
                  pragma
                    Assert
                      (Static =>
                         Size_Correct
                           (Status,
                            Base,
                            Count,
                            Cells'Last,
                            Slots (Nodes, N.Left) + 1));
                  pragma
                    Assert
                      (Static =>
                         Size_Correct
                           (Status,
                            Base,
                            Count,
                            Cells'Last,
                            Tail_Slots (N, Slots (Nodes, N.Left))));
                  pragma
                    Assert
                      (Static =>
                         Work_Correct
                           (Status,
                            Initial,
                            Expansions,
                            1 + Expansions_Needed (Nodes, N.Left)));
                  pragma
                    Assert
                      (Static =>
                         Work_Correct
                           (Status,
                            Initial,
                            Expansions,
                            Repeat_Work
                              (N, Expansions_Needed (Nodes, N.Left), 0)));
                  pragma
                    Assert
                      (Static => Tail_Count (N) = Boolean'Pos (N.Low > 0));
                  pragma
                    Assert
                      (Static =>
                         (if Status = Success
                          then
                            S = Base + 1
                            and then Image (Cells, Classes) (S).Op = Split
                            and then Image (Cells, Classes) (S).Next_1 = B
                            and then Image (Cells, Classes) (S).Next_2 = Next
                            and then Compiled_Shape
                                       (Nodes,
                                        N.Left,
                                        Image (Cells, Classes),
                                        S,
                                        Count,
                                        S,
                                        B)));
                  pragma
                    Assert
                      (Static =>
                         (if Status = Success
                          then
                            Tail_Shape
                              (Nodes,
                               N.Left,
                               Image (Cells, Classes),
                               Base,
                               Count,
                               Next,
                               A,
                               Tail_Count (N),
                               N.Unlimited)));
               else
                  Optional := Bounds.High - Bounds.Low;
                  pragma Assert (Static => N.Low <= N.High);
                  pragma Assert (Static => Optional = N.High - N.Low);
                  for K in 1 .. Optional loop
                     pragma
                       Loop_Invariant
                         (Static =>
                            Work_Correct
                              (Status,
                               Initial,
                               Expansions,
                               Optional_Work
                                 (K - 1, Expansions_Needed (Nodes, N.Left))));
                     pragma
                       Loop_Invariant
                         (Static =>
                            Size_Correct
                              (Status,
                               Base,
                               Count,
                               Cells'Last,
                               Optional_Slots (K - 1, Slots (Nodes, N.Left))));
                     pragma Loop_Invariant (Links_Valid (Cells, Count));
                     pragma Loop_Invariant (Count >= Count'Loop_Entry);
                     pragma
                       Loop_Invariant
                         (Static =>
                            Preserved
                              (Cells'Loop_Entry, Cells, Count'Loop_Entry));
                     pragma
                       Loop_Invariant
                         (Status in Success | State_Limit | Expansion_Limit);
                     pragma
                       Loop_Invariant
                         (if Status'Loop_Entry /= Success
                            then Status = Status'Loop_Entry);
                     pragma
                       Loop_Invariant
                         (Static =>
                            (if Status = Success then (A = Next or A > Base)));
                     pragma Loop_Invariant (A <= Count);
                     pragma
                       Loop_Invariant
                         (if Status = Success and Next > 0 then A > 0);
                     pragma
                       Loop_Invariant
                         (Static =>
                            (if Status = Success
                             then
                               Optional_Shape
                                 (Nodes,
                                  N.Left,
                                  Image (Cells, Classes),
                                  Base,
                                  Count,
                                  Next,
                                  A,
                                  K - 1)));
                     declare
                        Previous_Code  : constant Code_Array :=
                          Image (Cells, Classes)
                        with Ghost => Static;
                        Cut            : constant State_Id := Count
                        with Ghost => Static;
                        Previous_Entry : constant State_Id := A
                        with Ghost => Static;
                     begin
                        Build (Nodes.Data (Id).Left, A, B);
                        declare
                           Body_Code : constant Code_Array :=
                             Image (Cells, Classes)
                           with Ghost => Static;
                           Body_Last : constant State_Id := Count
                           with Ghost => Static;
                        begin
                           Emit (Split, B, Next, S);
                           if Status = Success then
                              pragma
                                Assert
                                  (Static =>
                                     Previous_Entry
                                     = Optional_Entry (Base, Cut, Next));
                              Lemma_Optional_Frame
                                (Nodes,
                                 N.Left,
                                 Previous_Code,
                                 Image (Cells, Classes),
                                 Base,
                                 Cut,
                                 Next,
                                 Previous_Entry,
                                 K - 1);
                              Lemma_Shape_Frame
                                (Nodes,
                                 N.Left,
                                 Body_Code,
                                 Image (Cells, Classes),
                                 Cut,
                                 Body_Last,
                                 Previous_Entry,
                                 B);
                           end if;
                        end;
                     end;
                     A := S;
                     pragma
                       Assert
                         (Static =>
                            Work_Correct
                              (Status,
                               Initial,
                               Expansions,
                               Optional_Work
                                 (K, Expansions_Needed (Nodes, N.Left))));
                     pragma
                       Assert
                         (Static =>
                            Size_Correct
                              (Status,
                               Base,
                               Count,
                               Cells'Last,
                               Optional_Slots (K, Slots (Nodes, N.Left))));
                     pragma
                       Assert
                         (Static =>
                            (if Status = Success
                             then
                               Optional_Shape
                                 (Nodes,
                                  N.Left,
                                  Image (Cells, Classes),
                                  Base,
                                  Count,
                                  Next,
                                  A,
                                  K)));
                  end loop;
                  pragma
                    Assert
                      (Static =>
                         Work_Correct
                           (Status,
                            Initial,
                            Expansions,
                            Optional_Work
                              (Optional, Expansions_Needed (Nodes, N.Left))));
                  pragma
                    Assert
                      (Static =>
                         Size_Correct
                           (Status,
                            Base,
                            Count,
                            Cells'Last,
                            Optional_Slots (Optional, Slots (Nodes, N.Left))));
                  pragma
                    Assert
                      (Static =>
                         Work_Correct
                           (Status,
                            Initial,
                            Expansions,
                            Repeat_Work
                              (N, Expansions_Needed (Nodes, N.Left), 0)));
                  pragma Assert (Static => not N.Unlimited);
                  pragma
                    Assert
                      (Static =>
                         Tail_Slots (N, Slots (Nodes, N.Left))
                         = Optional_Slots (Optional, Slots (Nodes, N.Left)));
                  pragma
                    Assert
                      (Static =>
                         Size_Correct
                           (Status,
                            Base,
                            Count,
                            Cells'Last,
                            Tail_Slots (N, Slots (Nodes, N.Left))));
                  pragma Assert (Static => Tail_Count (N) = N.High - N.Low);
                  pragma
                    Assert
                      (Static =>
                         (if Status = Success
                          then
                            Optional_Shape
                              (Nodes,
                               N.Left,
                               Image (Cells, Classes),
                               Base,
                               Count,
                               Next,
                               A,
                               N.High - N.Low)));
                  pragma
                    Assert
                      (Static =>
                         (if Status = Success
                          then
                            Tail_Shape
                              (Nodes,
                               N.Left,
                               Image (Cells, Classes),
                               Base,
                               Count,
                               Next,
                               A,
                               Tail_Count (N),
                               N.Unlimited)));
               end if;
               declare
                  Child_Size : constant Size_Bound := Slots (Nodes, N.Left)
                  with Ghost => Static;
                  Tail       : constant Tail_Size := Tail_Slots (N, Child_Size)
                  with Ghost => Static;
                  Tail_Last  : constant State_Id := Count
                  with Ghost => Static;
                  Tail_Entry : constant State_Id := A
                  with Ghost => Static;
                  Tail_Code  : constant Code_Array := Image (Cells, Classes)
                  with Ghost => Static;
               begin
                  if Status = Success then
                     Lemma_Tail_Closed
                       (Nodes,
                        N.Left,
                        Image (Cells, Classes),
                        Base,
                        Tail_Last,
                        Next,
                        Tail_Entry,
                        Tail_Count (N),
                        N.Unlimited);
                     Lemma_Tail_Frame
                       (Nodes,
                        N.Left,
                        Image (Cells, Classes),
                        Tail_Code,
                        Base,
                        Tail_Last,
                        Next,
                        Tail_Entry,
                        Tail_Count (N),
                        N.Unlimited);
                  end if;
                  pragma
                    Assert
                      (Static =>
                         Size_Correct (Status, Base, Count, Cells'Last, Tail));
                  pragma
                    Assert
                      (Static =>
                         (if Required = 0
                          then
                            Prefix_Slots (Tail, Required, Child_Size) = Tail));
                  for K in 1 .. Required loop
                     pragma
                       Loop_Invariant
                         (Static =>
                            Work_Correct
                              (Status,
                               Initial,
                               Expansions,
                               Repeat_Work
                                 (N,
                                  Expansions_Needed (Nodes, N.Left),
                                  (K - 1))));
                     pragma
                       Loop_Invariant
                         (Static =>
                            Size_Correct
                              (Status,
                               Base,
                               Count,
                               Cells'Last,
                               Prefix_Slots (Tail, K - 1, Child_Size)));
                     pragma Loop_Invariant (Links_Valid (Cells, Count));
                     pragma Loop_Invariant (Count >= Count'Loop_Entry);
                     pragma
                       Loop_Invariant
                         (Static =>
                            Preserved
                              (Cells'Loop_Entry, Cells, Count'Loop_Entry));
                     pragma
                       Loop_Invariant
                         (Status in Success | State_Limit | Expansion_Limit);
                     pragma
                       Loop_Invariant
                         (if Status'Loop_Entry /= Success
                            then Status = Status'Loop_Entry);
                     pragma
                       Loop_Invariant
                         (Static =>
                            (if Status = Success then (A = Next or A > Base)));
                     pragma Loop_Invariant (A <= Count);
                     pragma
                       Loop_Invariant
                         (if Status = Success and Next > 0 then A > 0);
                     pragma
                       Loop_Invariant
                         (Static =>
                            (if Status = Success
                             then
                               Copies_Shape
                                 (Nodes,
                                  N.Left,
                                  Image (Cells, Classes),
                                  Tail_Last,
                                  Count,
                                  Tail_Entry,
                                  A,
                                  K - 1)));
                     declare
                        Previous_Code  : constant Code_Array :=
                          Image (Cells, Classes)
                        with Ghost => Static;
                        Cut            : constant State_Id := Count
                        with Ghost => Static;
                        Previous_Entry : constant State_Id := A
                        with Ghost => Static;
                     begin
                        Build (Nodes.Data (Id).Left, A, B);
                        if Status = Success then
                           Lemma_Copies_Frame
                             (Nodes,
                              N.Left,
                              Previous_Code,
                              Image (Cells, Classes),
                              Tail_Last,
                              Cut,
                              Tail_Entry,
                              Previous_Entry,
                              K - 1);
                           Lemma_Copies_Join
                             (Nodes,
                              N.Left,
                              Image (Cells, Classes),
                              Tail_Last,
                              Cut,
                              Count,
                              Tail_Entry,
                              Previous_Entry,
                              B,
                              K);
                        end if;
                     end;
                     A := B;
                     pragma
                       Assert
                         (Static =>
                            Work_Correct
                              (Status,
                               Initial,
                               Expansions,
                               Repeat_Work
                                 (N, Expansions_Needed (Nodes, N.Left), K)));
                     pragma
                       Assert
                         (Static =>
                            Size_Correct
                              (Status,
                               Base,
                               Count,
                               Cells'Last,
                               Prefix_Slots (Tail, K, Child_Size)));
                     pragma
                       Assert
                         (Static =>
                            (if Status = Success
                             then
                               Copies_Shape
                                 (Nodes,
                                  N.Left,
                                  Image (Cells, Classes),
                                  Tail_Last,
                                  Count,
                                  Tail_Entry,
                                  A,
                                  K)));
                  end loop;
                  pragma
                    Assert
                      (Static =>
                         Size_Correct
                           (Status,
                            Base,
                            Count,
                            Cells'Last,
                            Prefix_Slots (Tail, Required, Child_Size)));
                  pragma
                    Assert
                      (Static =>
                         Expansions_Needed (Nodes, Id)
                         = Natural'Min
                             (Max_Expansions + 1,
                              Repeat_Work
                                (N,
                                 Expansions_Needed (Nodes, N.Left),
                                 Prefix_Copies (N))));
                  pragma
                    Assert
                      (Static =>
                         Work_Correct
                           (Status,
                            Initial,
                            Expansions,
                            Repeat_Work
                              (N,
                               Expansions_Needed (Nodes, N.Left),
                               Prefix_Copies (N))));
                  Lemma_Repeat_Size
                    (Nodes, Id, Status, Base, Count, Cells'Last);
                  pragma
                    Assert
                      (Static =>
                         Work_Correct
                           (Status,
                            Initial,
                            Expansions,
                            Expansions_Needed (Nodes, Id)));
                  pragma
                    Assert
                      (Static =>
                         Size_Correct
                           (Status,
                            Base,
                            Count,
                            Cells'Last,
                            Slots (Nodes, Id)));
                  if Status = Success then
                     Lemma_Tail_Frame
                       (Nodes,
                        N.Left,
                        Tail_Code,
                        Image (Cells, Classes),
                        Base,
                        Tail_Last,
                        Next,
                        Tail_Entry,
                        Tail_Count (N),
                        N.Unlimited);
                     Lemma_Repeat_Join
                       (Nodes,
                        Id,
                        Image (Cells, Classes),
                        Base,
                        Tail_Last,
                        Count,
                        Next,
                        Tail_Entry,
                        A);
                  end if;
               end;
               Entry_State := A;
         end case;
         if Status = Success then
            --  Structural closure works uniformly for all constructors,
            --  including after the split in an unbounded tail is patched.
            pragma
              Assert
                (Static =>
                   Compiled_Shape
                     (Nodes,
                      Id,
                      Image (Cells, Classes),
                      Base,
                      Count,
                      Next,
                      Entry_State));
            Lemma_Shape_Closed
              (Nodes,
               Id,
               Image (Cells, Classes),
               Base,
               Count,
               Next,
               Entry_State);
         end if;
      end Build;

   begin
      Count := 0;
      Status := Success;
      declare
         Final, Entry_State : State_Id;
      begin
         Emit (Accept_State, 0, 0, Final);
         pragma Assert (Static => Status = Success and Count = 1);
         Build (Root, Final, Entry_State);
         pragma Assert (Expansions <= Max_Expansions);
         Start := Entry_State;
      end;
   end Generate;

   --  Installing the search plan only changes the two result fields.
   --  None of the predicates selecting a filter depend on those fields.
   procedure Lemma_Plan_Stable (Self : Program)
   with
     Ghost => Static,
     Pre   => Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count,
     Post  =>
       Plan_For ((Self with delta Plan => Plan_For (Self), Valid => True))
       = Plan_For (Self);

   procedure Compile_Tree
     (Nodes  : Tree;
      Root   : Live_Node;
      Result : out Program;
      Status : out Compile_Status)
   is
      Keys : Operands (1 .. Root);
   begin
      Invalidate (Result);
      Prepare_Operands (Nodes, Root, Keys, Result.Classes, Status);
      if Status /= Success then
         return;
      end if;
      Generate
        (Nodes,
         Root,
         Keys,
         Result.Classes,
         Result.Code,
         Result.Count,
         Result.Start,
         Status);
      if Status = Success then
         Result.Block := Find_Block (Result);
         Result.Final.Id := Find_Final (Result);
         Result.Key.Id := Find_Key (Result);
         --  Search can start at the exit of a leading optional repeat
         --  when every accepting path must pass that exit. Whole
         --  matching and the simulator still use the original entry.
         Result.Restart.Id := Result.Start;
         if Result.Code (Result.Start).Op = Split then
            declare
               Skip : constant State_Id := Next_2 (Result.Code (Result.Start));
            begin
               if Mandatory_Entry (Result, Skip) then
                  Result.Restart.Id := Skip;
               end if;
            end;
         end if;
         Lemma_Plan_Stable (Result);
         Result.Plan := Plan_For (Result);
         Result.Valid := True;
         pragma Assert (Static => Internal_Valid (Result));
      end if;
   end Compile_Tree;
   function Is_Valid (Self : Program) return Boolean
   is (Self.Valid);
   function State_Count (Self : Program) return Natural
   is (Self.Count);

   function Consumes_To
     (Self   : Program;
      Before : State_Set;
      Byte   : Character;
      Source : Live_State;
      Target : State_Id) return Boolean
   is (Source <= Self.Capacity
       and then Before (Source)
       and then Self.Code (Source).Op = Consume
       and then Matches_Byte (Self.Classes, Self.Code (Source).Arg, Byte)
       and then Self.Code (Source).Next_1.Id = Target)
   with Ghost;

   function Epsilon_Edge
     (Self              : Program;
      Source            : Live_State;
      Target            : State_Id;
      At_First, At_Last : Boolean) return Boolean
   is (Target /= 0
       and then Source <= Self.Capacity
       and then (case Self.Code (Source).Op is
                   when Split    =>
                     Target = Self.Code (Source).Next_1.Id
                     or Target = Next_2 (Self.Code (Source)),
                   when At_Start =>
                     At_First and Target = Self.Code (Source).Next_1.Id,
                   when At_End   =>
                     At_Last and Target = Self.Code (Source).Next_1.Id,
                   when others   => False))
   with Ghost;

   --  Declarative bounded-path semantics, independent of the worklist.
   --  Steps counts epsilon edges, with anchors evaluated at this text boundary.
   function Epsilon_Reach
     (Self              : Program;
      Seeds             : State_Set;
      At_First, At_Last : Boolean;
      Target            : State_Id;
      Steps             : Natural) return Boolean
   is (Target in 1 .. Self.Count
       and then (Seeds (Target)
                 or else (Steps > 0
                          and then (for some Source in 1 .. Self.Count =>
                                      Epsilon_Edge
                                        (Self,
                                         Source,
                                         Target,
                                         At_First,
                                         At_Last)
                                      and then Epsilon_Reach
                                                 (Self,
                                                  Seeds,
                                                  At_First,
                                                  At_Last,
                                                  Source,
                                                  Steps - 1)))))
   with Ghost => Static, Subprogram_Variant => (Decreases => Steps);

   --  Ada array equality concerns the declared index range. Establish that
   --  the recursive relation depends only on elements in that range too.
   procedure Lemma_Reach_Extensional
     (Self              : Program;
      Left, Right       : State_Set;
      At_First, At_Last : Boolean;
      Steps             : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Steps),
     Pre                => Left = Right,
     Post               =>
       (for all Id in State_Id =>
          Epsilon_Reach (Self, Left, At_First, At_Last, Id, Steps)
          = Epsilon_Reach (Self, Right, At_First, At_Last, Id, Steps))
   is
   begin
      if Steps > 0 then
         Lemma_Reach_Extensional
           (Self, Left, Right, At_First, At_Last, Steps - 1);
      end if;
   end Lemma_Reach_Extensional;

   function Epsilon_Closed
     (Self : Program; Reached : State_Set; At_First, At_Last : Boolean)
      return Boolean
   is (for all Source in 1 .. Self.Count =>
         (if Reached (Source)
          then
            (for all Target in 1 .. Self.Count =>
               (if Epsilon_Edge (Self, Source, Target, At_First, At_Last)
                then Reached (Target)))))
   with Ghost => Static;

   procedure Lemma_Reach_Monotone
     (Self              : Program;
      Seeds             : State_Set;
      At_First, At_Last : Boolean;
      Small, Large      : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Small),
     Pre                => Small <= Large,
     Post               =>
       (for all Target in 1 .. Self.Count =>
          (if Epsilon_Reach (Self, Seeds, At_First, At_Last, Target, Small)
           then Epsilon_Reach (Self, Seeds, At_First, At_Last, Target, Large)))
   is
   begin
      if Small > 0 and then Small < Large then
         Lemma_Reach_Monotone
           (Self, Seeds, At_First, At_Last, Small - 1, Large - 1);
      end if;
   end Lemma_Reach_Monotone;

   --  A closed superset of the seeds contains every finite epsilon path.
   procedure Lemma_Closed_Reach
     (Self              : Program;
      Seeds, Reached    : State_Set;
      At_First, At_Last : Boolean;
      Steps             : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Steps),
     Pre                =>
       Epsilon_Closed (Self, Reached, At_First, At_Last)
       and (for all Id in 1 .. Self.Count =>
              (if Seeds (Id) then Reached (Id))),
     Post               =>
       (for all Target in 1 .. Self.Count =>
          (if Epsilon_Reach (Self, Seeds, At_First, At_Last, Target, Steps)
           then Reached (Target)))
   is
   begin
      if Steps > 0 then
         Lemma_Closed_Reach
           (Self, Seeds, Reached, At_First, At_Last, Steps - 1);
      end if;
   end Lemma_Closed_Reach;

   function Cardinality (Items : State_Set; Last : State_Id) return Natural
   is (if Last = 0
       then 0
       else Cardinality (Items, Last - 1) + Boolean'Pos (Items (Last)))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last),
     Post               => Cardinality'Result <= Last;

   procedure Lemma_Empty_Count (Items : State_Set; Last : State_Id)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last),
     Pre                => (for all K in 1 .. Last => not Items (K)),
     Post               => Cardinality (Items, Last) = 0
   is
   begin
      if Last > 0 then
         Lemma_Empty_Count (Items, Last - 1);
      end if;
   end Lemma_Empty_Count;

   procedure Lemma_Add_Count
     (Before, After : State_Set; Id : Live_State; Last : State_Id)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last),
     Pre                =>
       not Before (Id)
       and After (Id)
       and (for all K in State_Id => (if K /= Id then Before (K) = After (K))),
     Post               =>
       Cardinality (After, Last)
       = Cardinality (Before, Last) + (if Id <= Last then 1 else 0)
   is
   begin
      if Last > 0 then
         Lemma_Add_Count (Before, After, Id, Last - 1);
      end if;
   end Lemma_Add_Count;

   procedure Lemma_Count_Missing
     (Items : State_Set; Id : Live_State; Last : State_Id)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last),
     Pre                => Id <= Last and not Items (Id),
     Post               => Cardinality (Items, Last) < Last
   is
   begin
      if Id < Last then
         Lemma_Count_Missing (Items, Id, Last - 1);
      end if;
   end Lemma_Count_Missing;

   function Outside_Empty (Self : Program; Items : State_Set) return Boolean
   is (for all Id in State_Id =>
         (if Id not in 1 .. Self.Count then not Items (Id)))
   with Ghost => Static;

   procedure Lemma_Count_Equal (Left, Right : State_Set; Last : State_Id)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last),
     Pre                => (for all Id in 1 .. Last => Left (Id) = Right (Id)),
     Post               => Cardinality (Left, Last) = Cardinality (Right, Last)
   is
   begin
      if Last > 0 then
         Lemma_Count_Equal (Left, Right, Last - 1);
      end if;
   end Lemma_Count_Equal;

   --  A stale index is harmless. Only a round trip through the current
   --  dense prefix witnesses membership. Slot zero is a possible byte-step
   --  target, never an instruction to process in the closure.
   function Contains (Items : Sparse_Set; Id : State_Id) return Boolean
   is (if Id = 0
       then Items.Has_Zero
       else
         Id <= Items.Capacity
         and then Items.Index (Id).Id in 1 .. Items.Length
         and then Items.Index (Id).Id <= Items.Capacity
         and then Items.Dense (Items.Index (Id).Id).Id = Id)
   with Inline;

   function View (Items : Sparse_Set) return State_Set
   with
     Ghost => Static,
     Post  =>
       (for all Id in State_Id => View'Result (Id) = Contains (Items, Id))
   is
   begin
      return [for Id in State_Id => Contains (Items, Id)];
   end View;

   function Sparse_Valid (Items : Sparse_Set; Bound : State_Id) return Boolean
   is (Items.Capacity = Bound
       and then Items.Length <= Bound
       and then Items.Length = Cardinality (View (Items), Bound)
       and then (for all I in 1 .. Items.Length =>
                   Items.Dense (I).Id in 1 .. Bound
                   and then Items.Index (Items.Dense (I).Id).Id = I))
   with Ghost => Static;

   function Matcher_Valid (Work : Matcher) return Boolean
   is (Work.Capacity = 0 or else Sparse_Valid (Work.Current, Work.Capacity));

   procedure Initialize (Work : out Matcher) is
   begin
      if Work.Capacity = 0 then
         Work := (Capacity => 0);
         return;
      end if;
      Work.Current := (Capacity => Work.Capacity, others => <>);
      Lemma_Empty_Count (View (Work.Current), Work.Capacity);
   end Initialize;

   procedure Clear (Items : in out Sparse_Set; Bound : State_Id)
   with
     Pre  => (Static => Sparse_Valid (Items, Bound)),
     Post =>
       (Static =>
          Sparse_Valid (Items, Bound)
          and then Items.Length = 0
          and then Items.Dense = Items.Dense'Old
          and then (for all Id in State_Id => not View (Items) (Id)))
   is
   begin
      Items.Length := 0;
      Items.Has_Zero := False;
      Lemma_Empty_Count (View (Items), Bound);
   end Clear;

   procedure Include
     (Items : in out Sparse_Set; Id : State_Id; Bound : State_Id)
   with
     Inline_Always,
     Pre  => (Static => Sparse_Valid (Items, Bound) and then Id <= Bound),
     Post =>
       (Static =>
          Sparse_Valid (Items, Bound)
          and then Items.Length >= Items.Length'Old
          and then Items.Length - Items.Length'Old <= 1
          and then (for all I in 1 .. Bound =>
                      (if I <= Items.Length'Old or I > Items.Length
                       then Items.Dense (I).Id = Items.Dense'Old (I).Id))
          and then (for all K in State_Id =>
                      View (Items) (K)
                      = (K = Id or else View (Items'Old) (K))))
   is
      Before : constant State_Set := View (Items)
      with Ghost => Static;
   begin
      if Id = 0 then
         Items.Has_Zero := True;
         Lemma_Count_Equal (Before, View (Items), Bound);
      elsif not Contains (Items, Id) then
         Lemma_Count_Missing (Before, Id, Bound);
         Items.Length := Items.Length + 1;
         Items.Dense (Items.Length) := (Id => Id);
         Items.Index (Id) := (Id => Items.Length);
         Lemma_Add_Count (Before, View (Items), Id, Bound);
      end if;
   end Include;

   --  Reuse the queue in place. Each processed state appends at most one
   --  successor, so the unread suffix of the old queue stays intact.
   procedure Advance
     (Self : Program; Byte : Character; Items : in out Sparse_Set)
   with
     Pre  =>
       (Static =>
          Links_Valid (Self) and then Sparse_Valid (Items, Self.Count)),
     Post =>
       (Static =>
          Sparse_Valid (Items, Self.Count)
          and then (for all Target in State_Id =>
                      View (Items) (Target)
                      = (for some Source in 1 .. Self.Count =>
                           Consumes_To
                             (Self, View (Items'Old), Byte, Source, Target))))
   is
      Last   : constant State_Id := Items.Length;
      Before : constant Sparse_Set := Items
      with Ghost => Static;
   begin
      Clear (Items, Self.Count);
      for I in 1 .. Last loop
         declare
            Id : constant Live_State := Items.Dense (I).Id;
         begin
            if Self.Code (Id).Op = Consume
              and then Matches_Byte (Self.Classes, Self.Code (Id).Arg, Byte)
            then
               Include (Items, Self.Code (Id).Next_1.Id, Self.Count);
            end if;
         end;
         pragma Loop_Invariant (Static => Sparse_Valid (Items, Self.Count));
         pragma Loop_Invariant (Static => Items.Length <= I);
         pragma
           Loop_Invariant
             (Static =>
                (for all K in 1 .. Last =>
                   (if K > I then Items.Dense (K).Id = Before.Dense (K).Id)));
         pragma
           Loop_Invariant
             (Static =>
                (for all Target in State_Id =>
                   View (Items) (Target)
                   = (for some Source in 1 .. Self.Count =>
                        Before.Index (Source).Id <= I
                        and then Consumes_To
                                   (Self,
                                    View (Before),
                                    Byte,
                                    Source,
                                    Target))));
      end loop;
   end Advance;

   function Accepting (Self : Program; Items : State_Set) return Boolean
   is (for some Id in 1 .. Self.Count =>
         Id <= Self.Capacity
         and then Items (Id)
         and then Self.Code (Id).Op = Accept_State)
   with Ghost => Static;

   procedure Sparse_Closure
     (Self              : Program;
      At_First, At_Last : Boolean;
      Result            : in out Sparse_Set;
      Seen              : out Boolean)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       (Static =>
          Links_Valid (Self) and then Sparse_Valid (Result, Self.Count)),
     Post   =>
       (Static =>
          Sparse_Valid (Result, Self.Count)
          and then Seen = Accepting (Self, View (Result))
          and then Outside_Empty (Self, View (Result))
          and then Epsilon_Closed (Self, View (Result), At_First, At_Last)
          and then (for all Id in State_Id =>
                      View (Result) (Id)
                      = Epsilon_Reach
                          (Self,
                           View (Result'Old),
                           At_First,
                           At_Last,
                           Id,
                           Self.Count)))
   is
      Seeds   : constant State_Set := View (Result)
      with Ghost => Static;
      Reached : State_Set
      with Ghost => Static;
      --  Append-only worklist. Each reached state has exactly one slot;
      --  processed slots form a prefix. No linked-list acyclicity assumption.

      Done : State_Id := 0;
      S    : State_Id;

      type Depth_Array is array (State_Id) of Natural;
      Depth : Depth_Array := [others => 0]
      with Ghost => Static;
      Limit : Natural range 0 .. Max_States := 0
      with Ghost => Static;

      function Certified return Boolean
      is (for all Id in 1 .. Self.Count =>
            (if Reached (Id)
             then
               Depth (Id) <= Limit
               and then Epsilon_Reach
                          (Self, Seeds, At_First, At_Last, Id, Depth (Id))))
      with Ghost => Static;

      function Queue_Valid return Boolean
      is (Sparse_Valid (Result, Self.Count)
          and then Reached = View (Result)
          and then Done <= Result.Length
          and then Result.Length <= Self.Count
          and then Result.Length = Cardinality (Reached, Self.Count)
          and then (for all I in 1 .. Result.Length =>
                      Result.Dense (I).Id in 1 .. Self.Count
                      and then Reached (Result.Dense (I).Id)
                      and then Result.Index (Result.Dense (I).Id).Id = I)
          and then (for all Id in 1 .. Self.Count =>
                      (if Reached (Id)
                       then
                         Result.Index (Id).Id in 1 .. Result.Length
                         and then Result.Dense (Result.Index (Id).Id).Id
                                  = Id)))
      with Ghost => Static;

      function Processed_Closed return Boolean
      is (for all I in 1 .. Done =>
            (for all Target in 1 .. Self.Count =>
               (if Epsilon_Edge
                     (Self, Result.Dense (I).Id, Target, At_First, At_Last)
                then Reached (Target))))
      with Ghost => Static, Pre => Queue_Valid;

      procedure Push (Id : State_Id; From : State_Id)
      with
        Always_Terminates,
        Inline_Always,
        Pre  =>
          (Static =>
             Outside_Empty (Self, Reached)
             and Certified
             and Queue_Valid
             and Id <= Self.Count
             and (Id = 0
                  or else (From in 1 .. Self.Count
                           and then Reached (From)
                           and then Depth (From) < Limit
                           and then Epsilon_Edge
                                      (Self, From, Id, At_First, At_Last)))),
        Post =>
          (Static =>
             Certified
             and Queue_Valid
             and Outside_Empty (Self, Reached)
             and Done = Done'Old
             and Result.Length >= Result.Length'Old
             and (for all I in 1 .. Result.Length'Old =>
                    Result.Dense (I).Id = Result.Dense'Old (I).Id)
             and (for all K in 1 .. Self.Count =>
                    (if Reached'Old (K)
                     then Reached (K) and Depth (K) = Depth'Old (K)))
             and (if Id /= 0 then Reached (Id)))
      is
      begin
         if Id /= 0 then
            Depth (Id) :=
              (if Reached (Id) then Depth (Id) else Depth (From) + 1);
            Include (Result, Id, Self.Count);
            Reached := View (Result);
         end if;
      end Push;

      --  At exhaustion the dense prefix enumerates exactly the live
      --  bits. Use the inverse index to rule out a missed accept state.
      procedure Summarize
      with
        Always_Terminates,
        Ghost => Static,
        Pre   =>
          Self.Count <= Self.Capacity
          and then Queue_Valid
          and then Done = Result.Length
          and then Outside_Empty (Self, Reached)
          and then Seen
                   = (for some I in 1 .. Done =>
                        Self.Code (Result.Dense (I).Id).Op = Accept_State),
        Post  =>
          Outside_Empty (Self, View (Result))
          and then Seen = Accepting (Self, View (Result))
      is
      begin
         if not Seen then
            pragma
              Assert
                (for all Id in 1 .. Self.Count =>
                   (if Reached (Id)
                    then
                      Self.Code (Result.Dense (Result.Index (Id).Id).Id).Op
                      /= Accept_State));
         end if;
         pragma Assert (Seen = Accepting (Self, Reached));
      end Summarize;

      --  Promote the path certificates without an executable state scan.
      procedure Finish
      with
        Always_Terminates,
        Ghost => Static,
        Pre   =>
          Certified
          and then Queue_Valid
          and then Processed_Closed
          and then Done = Result.Length
          and then Outside_Empty (Self, Reached)
          and then Limit <= Self.Count,
        Post  =>
          Epsilon_Closed (Self, Reached, At_First, At_Last)
          and then (for all Id in State_Id =>
                      (if Reached (Id)
                       then
                         Epsilon_Reach
                           (Self, Seeds, At_First, At_Last, Id, Self.Count)))
      is
      begin
         for Id in 1 .. Self.Count loop
            if Reached (Id) then
               pragma Assert (Result.Index (Id).Id in 1 .. Done);
               pragma
                 Assert
                   (for all Target in 1 .. Self.Count =>
                      (if Epsilon_Edge
                            (Self,
                             Result.Dense (Result.Index (Id).Id).Id,
                             Target,
                             At_First,
                             At_Last)
                       then Reached (Target)));
               Lemma_Reach_Monotone
                 (Self, Seeds, At_First, At_Last, Depth (Id), Self.Count);
            end if;
            pragma
              Loop_Invariant
                (Static =>
                   (for all K in 1 .. Id =>
                      (if Reached (K)
                       then
                         Epsilon_Reach
                           (Self, Seeds, At_First, At_Last, K, Self.Count))));
            pragma
              Loop_Invariant
                (for all Source in 1 .. Id =>
                   (if Reached (Source)
                    then
                      (for all Target in 1 .. Self.Count =>
                         (if Epsilon_Edge
                               (Self, Source, Target, At_First, At_Last)
                          then Reached (Target)))));
         end loop;
      end Finish;
   begin
      --  The queue already contains the seeds. Only live states
      --  propagate, so discard a possible edge to the sentinel.
      Seen := False;
      Result.Has_Zero := False;
      Reached := View (Result);
      Lemma_Count_Equal (Seeds, Reached, Self.Count);
      pragma Assert (Static => Queue_Valid);
      pragma Assert (Static => Certified);
      for Iteration in 1 .. Self.Count loop
         pragma Loop_Invariant (Static => Processed_Closed);
         pragma Loop_Invariant (Static => Certified and Queue_Valid);
         pragma Loop_Invariant (Static => Outside_Empty (Self, Reached));
         pragma
           Loop_Invariant
             (Static =>
                Seen
                = (for some I in 1 .. Done =>
                     Self.Code (Result.Dense (I).Id).Op = Accept_State));
         pragma
           Loop_Invariant
             (Static => Limit = Iteration - 1 and Done = Iteration - 1);
         pragma
           Loop_Invariant
             (Static =>
                (for all K in 1 .. Self.Count =>
                   (if Seeds (K) then Reached (K))));
         exit when Done = Result.Length;
         S := Result.Dense (Iteration).Id;
         Limit := Iteration;
         case Self.Code (S).Op is
            when Split        =>
               Push (Self.Code (S).Next_1.Id, S);
               Push (Next_2 (Self.Code (S)), S);

            when At_Start     =>
               if At_First then
                  Push (Self.Code (S).Next_1.Id, S);
               end if;

            when At_End       =>
               if At_Last then
                  Push (Self.Code (S).Next_1.Id, S);
               end if;

            when Accept_State =>
               Seen := True;

            when others       =>
               null;
         end case;
         Done := Iteration;
         pragma Assert (Static => Processed_Closed);
      end loop;
      pragma Assert (Static => Done = Result.Length);
      Summarize;
      Finish;
      pragma
        Assert (Static => Epsilon_Closed (Self, Reached, At_First, At_Last));
      Lemma_Closed_Reach (Self, Seeds, Reached, At_First, At_Last, Self.Count);
   end Sparse_Closure;

   --  Closure ignores sentinel zero and every slot outside the live prefix.
   procedure Lemma_Reach_Live_Equal
     (Self              : Program;
      Left, Right       : State_Set;
      At_First, At_Last : Boolean;
      Steps             : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Steps),
     Pre                =>
       (for all Id in 1 .. Self.Count => Left (Id) = Right (Id)),
     Post               =>
       (for all Id in State_Id =>
          Epsilon_Reach (Self, Left, At_First, At_Last, Id, Steps)
          = Epsilon_Reach (Self, Right, At_First, At_Last, Id, Steps))
   is
   begin
      if Steps > 0 then
         Lemma_Reach_Live_Equal
           (Self, Left, Right, At_First, At_Last, Steps - 1);
      end if;
   end Lemma_Reach_Live_Equal;

   --  Lift the sparse worklist theorem to arbitrary Boolean seed sets.
   --  Unused capacity and the zero sentinel cannot enter the closure.
   procedure Closure
     (Self              : Program;
      Seeds             : State_Set;
      At_First, At_Last : Boolean;
      Reached           : out State_Set)
   with
     Ghost  => Static,
     Global => null,
     Always_Terminates,
     Pre    => Links_Valid (Self),
     Post   =>
       not Reached (0)
       and (for all Id in 1 .. Self.Count => (if Seeds (Id) then Reached (Id)))
   is
      pragma
        Postcondition
          (Static =>
             Outside_Empty (Self, Reached)
             and Epsilon_Closed (Self, Reached, At_First, At_Last)
             and (for all Id in State_Id =>
                    Reached (Id)
                    = Epsilon_Reach
                        (Self, Seeds, At_First, At_Last, Id, Self.Count)));
      Input : Sparse_Set (Self.Count);
      Seen  : Boolean;
   begin
      Lemma_Empty_Count (View (Input), Self.Count);
      for Id in 1 .. Self.Count loop
         if Seeds (Id) then
            Include (Input, Id, Self.Count);
         end if;
         pragma Loop_Invariant (Sparse_Valid (Input, Self.Count));
         pragma
           Loop_Invariant
             (for all K in 1 .. Self.Count =>
                View (Input) (K) = (K <= Id and then Seeds (K)));
      end loop;
      Lemma_Reach_Live_Equal
        (Self, Seeds, View (Input), At_First, At_Last, Self.Count);
      Sparse_Closure (Self, At_First, At_Last, Input, Seen);
      Reached := View (Input);
      pragma Assert (Seen = Accepting (Self, Reached));
   end Closure;

   --  Every bypass leads to Tail, a straight chain down to an end
   --  anchor or acceptance. A star has one split at Head and a word
   --  of byte tests from Atom down to Head + 1. Bounded byte runs
   --  store one test and one split per optional copy.
   function Valid_Block (Self : Program; R : Repeat_Block) return Boolean
   is (Self.Count <= Self.Capacity
       and then R.Bottom /= 0
       and then R.Bottom <= R.Tail
       and then R.Tail < R.Head
       and then R.Head <= Self.Count
       and then R.Atom in 1 .. Self.Count
       and then Self.Code (1).Op = Accept_State
       and then (for all I in 2 .. R.Tail =>
                   Self.Code (I).Next_1.Id = I - 1
                   and then Self.Code (I).Op
                            = (if I = R.Bottom then At_End else Consume))
       and then (if R.Head = R.Tail + 1
                 then
                   Self.Code (R.Head).Op = Split
                   and then Self.Code (R.Head).Next_1.Id = R.Atom
                   and then Next_2 (Self.Code (R.Head)) = R.Tail
                   and then R.Atom > R.Head
                   and then (for all I in R.Head + 1 .. R.Atom =>
                               Self.Code (I).Op = Consume
                               and then Self.Code (I).Next_1.Id = I - 1)
                 else
                   (R.Head - R.Tail) mod 2 = 0
                   and then (for all I in R.Tail + 1 .. R.Head =>
                               Self.Code (I).Next_1.Id = I - 1
                               and then (if (I - R.Tail) mod 2 = 0
                                         then
                                           Self.Code (I).Op = Split
                                           and then Next_2 (Self.Code (I))
                                                    = R.Tail
                                         else
                                           Self.Code (I).Op = Consume
                                           and then Self.Code (I).Arg
                                                    = Self.Code (R.Atom)
                                                        .Arg))));

   function Find_Block (Self : Program) return Repeat_Block is
   begin
      for H in reverse 1 .. Self.Count loop
         if Self.Code (H).Op = Split then
            declare
               R : constant Repeat_Block :=
                 (Head   => H,
                  Tail   => Next_2 (Self.Code (H)),
                  Atom   => Self.Code (H).Next_1.Id,
                  Bottom =>
                    1
                    + Boolean'Pos (H > 2 and then Self.Code (2).Op = At_End));
            begin
               if Valid_Block (Self, R) then
                  return R;
               end if;
            end;
            exit;
         end if;
      end loop;
      return (others => 0);
   end Find_Block;

   --  Any interior restart can consume only bytes in the initial
   --  closure. Build its summary on the general search path only, from
   --  the worklist we already have. Keep its temporary masks off the
   --  stack while Run_With is simulating or caching transitions.
   function First_Bytes (Self : Program; States : Sparse_Set) return Byte_Set
   with
     No_Inline,
     Global => null,
     Pre    =>
       (Static =>
          Links_Valid (Self) and then Sparse_Valid (States, Self.Count)),
     Post   =>
       (Static =>
          (for all K in 1 .. Self.Count =>
             (if View (States) (K) and then Self.Code (K).Op = Consume
              then
                (for all C in Character =>
                   (if Matches_Byte (Self.Classes, Self.Code (K).Arg, C)
                    then First_Bytes'Result (C))))))
   is
      Result : Byte_Set := Empty_Bytes;
   begin
      for I in 1 .. States.Length loop
         declare
            Id : constant Live_State := States.Dense (I).Id;
         begin
            if Self.Code (Id).Op = Consume then
               Result := Result or Members (Self.Classes, Self.Code (Id).Arg);
            end if;
         end;
         pragma
           Loop_Invariant
             (Static =>
                (for all K in 1 .. Self.Count =>
                   (if View (States) (K)
                      and then States.Index (K).Id <= I
                      and then Self.Code (K).Op = Consume
                    then
                      (for all C in Character =>
                         (if Matches_Byte (Self.Classes, Self.Code (K).Arg, C)
                          then Result (C))))));
      end loop;
      return Result;
   end First_Bytes;

   --  Set-based NFA semantics. These definitions neither call Advance nor
   --  Closure nor Run; byte edges, epsilon paths, and text positions are
   --  specified independently of the executable simulator.
   function Model_Closure
     (Self : Program; Seeds : State_Set; At_First, At_Last : Boolean)
      return State_Set
   with
     Ghost => Static,
     Post  =>
       (for all Id in State_Id =>
          Model_Closure'Result (Id)
          = Epsilon_Reach (Self, Seeds, At_First, At_Last, Id, Self.Count))
   is
   begin
      return
        [for Id in State_Id =>
           Epsilon_Reach (Self, Seeds, At_First, At_Last, Id, Self.Count)];
   end Model_Closure;

   function Model_Step
     (Self : Program; Before : State_Set; Byte : Character; Restart : Boolean)
      return State_Set
   with
     Ghost => Static,
     Post  =>
       (for all Target in State_Id =>
          Model_Step'Result (Target)
          = ((Restart and Target = Self.Start)
             or else (for some Source in 1 .. Self.Count =>
                        Consumes_To (Self, Before, Byte, Source, Target))))
   is
   begin
      return
        [for Target in State_Id =>
           (Restart and Target = Self.Start)
           or else (for some Source in 1 .. Self.Count =>
                      Consumes_To (Self, Before, Byte, Source, Target))];
   end Model_Step;

   function Model_Start (Self : Program) return State_Set
   with
     Ghost => Static,
     Post  =>
       (for all Id in State_Id => Model_Start'Result (Id) = (Id = Self.Start))
   is
   begin
      return [for Id in State_Id => Id = Self.Start];
   end Model_Start;

   function Model_States
     (Self : Program; Text : String; Whole : Boolean; Offset : Natural)
      return State_Set
   with
     Ghost              => Static,
     Pre                => Offset <= Text'Length,
     Subprogram_Variant => (Decreases => Offset),
     Post               =>
       Model_States'Result
       = (if Offset = 0
          then Model_Closure (Self, Model_Start (Self), True, Text'Length = 0)
          else
            Model_Closure
              (Self,
               Model_Step
                 (Self,
                  Model_States (Self, Text, Whole, Offset - 1),
                  Text (Text'First + (Offset - 1)),
                  not Whole),
               False,
               Offset = Text'Length))
   is
   begin
      if Offset = 0 then
         return
           Model_Closure (Self, Model_Start (Self), True, Text'Length = 0);
      else
         return
           Model_Closure
             (Self,
              Model_Step
                (Self,
                 Model_States (Self, Text, Whole, Offset - 1),
                 Text (Text'First + (Offset - 1)),
                 not Whole),
              False,
              Offset = Text'Length);
      end if;
   end Model_States;

   --  Reuse the proved closure algorithm to establish properties of the
   --  independently defined model. This lemma is erased with other ghosts.
   procedure Lemma_Model_Closure_Properties
     (Self : Program; Seeds : State_Set; At_First, At_Last : Boolean)
   with
     Ghost => Static,
     Pre   => Links_Valid (Self),
     Post  =>
       Epsilon_Closed
         (Self,
          Model_Closure (Self, Seeds, At_First, At_Last),
          At_First,
          At_Last)
       and (for all Id in 1 .. Self.Count =>
              (if Seeds (Id)
               then Model_Closure (Self, Seeds, At_First, At_Last) (Id)))
   is
      Reached : State_Set;
   begin
      Closure (Self, Seeds, At_First, At_Last, Reached);
      pragma Assert (Reached = Model_Closure (Self, Seeds, At_First, At_Last));
   end Lemma_Model_Closure_Properties;

   procedure Lemma_Model_Edge
     (Self           : Program;
      Text           : String;
      Whole          : Boolean;
      Offset         : Natural;
      Source, Target : Live_State)
   with
     Ghost => Static,
     Pre   =>
       Links_Valid (Self)
       and then Offset <= Text'Length
       and then Source <= Self.Count
       and then Target <= Self.Count
       and then Model_States (Self, Text, Whole, Offset) (Source)
       and then Epsilon_Edge
                  (Self, Source, Target, Offset = 0, Offset = Text'Length),
     Post  => Model_States (Self, Text, Whole, Offset) (Target)
   is
   begin
      if Offset = 0 then
         Lemma_Model_Closure_Properties
           (Self, Model_Start (Self), True, Text'Length = 0);
      else
         Lemma_Model_Closure_Properties
           (Self,
            Model_Step
              (Self,
               Model_States (Self, Text, Whole, Offset - 1),
               Text (Text'First + (Offset - 1)),
               not Whole),
            False,
            Offset = Text'Length);
      end if;
   end Lemma_Model_Edge;

   procedure Lemma_Model_Consume
     (Self           : Program;
      Text           : String;
      Whole          : Boolean;
      Offset         : Natural;
      Source, Target : Live_State)
   with
     Ghost => Static,
     Pre   =>
       Links_Valid (Self)
       and then Offset < Text'Length
       and then Source <= Self.Count
       and then Target <= Self.Count
       and then Consumes_To
                  (Self,
                   Model_States (Self, Text, Whole, Offset),
                   Text (Text'First + Offset),
                   Source,
                   Target),
     Post  => Model_States (Self, Text, Whole, Offset + 1) (Target)
   is
   begin
      Lemma_Model_Closure_Properties
        (Self,
         Model_Step
           (Self,
            Model_States (Self, Text, Whole, Offset),
            Text (Text'First + Offset),
            not Whole),
         False,
         Offset + 1 = Text'Length);
   end Lemma_Model_Consume;

   procedure Lemma_Path_States
     (Self              : Program;
      Entry_State, Stop : Live_State;
      Text              : String;
      Whole             : Boolean;
      First, Last       : Natural;
      Fuel              : Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Links_Valid (Self)
       and then Entry_State <= Self.Count
       and then Stop <= Self.Count
       and then First <= Last
       and then Last <= Text'Length
       and then Model_States (Self, Text, Whole, First) (Entry_State)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Entry_State,
                   Stop,
                   Text,
                   First,
                   Last,
                   Fuel),
     Post               => Model_States (Self, Text, Whole, Last) (Stop),
     Subprogram_Variant => (Decreases => Fuel)
   is
      Target : State_Id;
   begin
      if Entry_State /= Stop then
         case Self.Code (Entry_State).Op is
            when Consume             =>
               Target := Self.Code (Entry_State).Next_1.Id;
               Lemma_Model_Consume
                 (Self, Text, Whole, First, Entry_State, Target);
               Lemma_Path_States
                 (Self, Target, Stop, Text, Whole, First + 1, Last, Fuel - 1);

            when Split               =>
               if Fragment_Path
                    (Image (Self.Code, Self.Classes),
                     Self.Code (Entry_State).Next_1.Id,
                     Stop,
                     Text,
                     First,
                     Last,
                     Fuel - 1)
               then
                  Target := Self.Code (Entry_State).Next_1.Id;
               else
                  Target := Next_2 (Self.Code (Entry_State));
               end if;
               Lemma_Model_Edge
                 (Self, Text, Whole, First, Entry_State, Target);
               Lemma_Path_States
                 (Self, Target, Stop, Text, Whole, First, Last, Fuel - 1);

            when At_Start | At_End   =>
               Target := Self.Code (Entry_State).Next_1.Id;
               Lemma_Model_Edge
                 (Self, Text, Whole, First, Entry_State, Target);
               Lemma_Path_States
                 (Self, Target, Stop, Text, Whole, First, Last, Fuel - 1);

            when Dead | Accept_State =>
               null;
         end case;
      end if;
   end Lemma_Path_States;

   function Boundary_Seeds
     (Self : Program; Text : String; Whole : Boolean; Offset : Natural)
      return State_Set
   is (if Offset = 0
       then Model_Start (Self)
       else
         Model_Step
           (Self,
            Model_States (Self, Text, Whole, Offset - 1),
            Text (Text'First + (Offset - 1)),
            not Whole))
   with Ghost => Static, Pre => Offset <= Text'Length;

   procedure Lemma_Model_Seeds
     (Self : Program; Text : String; Whole : Boolean; Offset : Natural)
   with
     Ghost => Static,
     Pre   => Offset <= Text'Length,
     Post  =>
       (for all Id in State_Id =>
          Model_States (Self, Text, Whole, Offset) (Id)
          = Epsilon_Reach
              (Self,
               Boundary_Seeds (Self, Text, Whole, Offset),
               Offset = 0,
               Offset = Text'Length,
               Id,
               Self.Count))
   is
   begin
      if Offset = 0 then
         Lemma_Reach_Extensional
           (Self,
            Boundary_Seeds (Self, Text, Whole, Offset),
            Model_Start (Self),
            True,
            Text'Length = 0,
            Self.Count);
      else
         Lemma_Reach_Extensional
           (Self,
            Boundary_Seeds (Self, Text, Whole, Offset),
            Model_Step
              (Self,
               Model_States (Self, Text, Whole, Offset - 1),
               Text (Text'First + (Offset - 1)),
               not Whole),
            False,
            Offset = Text'Length,
            Self.Count);
      end if;
   end Lemma_Model_Seeds;

   function Reverse_Budget
     (Self : Program; Offset, Epsilon_Steps : Natural) return Path_Steps
   is (To_Big_Integer (Offset)
       * (To_Big_Integer (Self.Count) + 1)
       + To_Big_Integer (Epsilon_Steps))
   with Ghost => Static, Pre => Epsilon_Steps <= Self.Count;

   --  Reconstruct a prefix backwards while carrying an already valid suffix
   --  to an accepting state. The accepting endpoint cannot occur inside the
   --  prefix because it has no outgoing instructions.
   procedure Lemma_Reach_Prepend
     (Self                        : Program;
      Source, Stop                : Live_State;
      Text                        : String;
      Whole                       : Boolean;
      Offset, Last, Epsilon_Steps : Natural;
      Fuel                        : Path_Steps;
      First                       : out Natural;
      Total_Fuel                  : out Path_Steps)
   with
     Ghost              => Static,
     Pre                =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Source <= Self.Count
       and then Stop <= Self.Count
       and then Self.Code (Stop).Op = Accept_State
       and then Offset <= Last
       and then Last <= Text'Length
       and then Epsilon_Steps <= Self.Count
       and then Epsilon_Reach
                  (Self,
                   Boundary_Seeds (Self, Text, Whole, Offset),
                   Offset = 0,
                   Offset = Text'Length,
                   Source,
                   Epsilon_Steps)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Source,
                   Stop,
                   Text,
                   Offset,
                   Last,
                   Fuel),
     Post               =>
       First <= Offset
       and then (if Whole then First = 0)
       and then Total_Fuel
                <= Fuel + Reverse_Budget (Self, Offset, Epsilon_Steps)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Self.Start,
                   Stop,
                   Text,
                   First,
                   Last,
                   Total_Fuel),
     Subprogram_Variant => (Decreases => Offset, Decreases => Epsilon_Steps)
   is
      Seeds : constant State_Set := Boundary_Seeds (Self, Text, Whole, Offset);
   begin
      if Seeds (Source) then
         if Offset = 0 or else (not Whole and Source = Self.Start) then
            First := Offset;
            Total_Fuel := Fuel;
            return;
         end if;
         for Pred in 1 .. Self.Count loop
            if Consumes_To
                 (Self,
                  Model_States (Self, Text, Whole, Offset - 1),
                  Text (Text'First + (Offset - 1)),
                  Pred,
                  Source)
            then
               pragma
                 Assert
                   (Fragment_Path
                      (Image (Self.Code, Self.Classes),
                       Pred,
                       Stop,
                       Text,
                       Offset - 1,
                       Last,
                       Fuel + 1));
               Lemma_Model_Seeds (Self, Text, Whole, Offset - 1);
               Lemma_Reach_Prepend
                 (Self,
                  Pred,
                  Stop,
                  Text,
                  Whole,
                  Offset - 1,
                  Last,
                  Self.Count,
                  Fuel + 1,
                  First,
                  Total_Fuel);
               return;
            end if;
            pragma
              Loop_Invariant
                (for all K in 1 .. Pred =>
                   not Consumes_To
                         (Self,
                          Model_States (Self, Text, Whole, Offset - 1),
                          Text (Text'First + (Offset - 1)),
                          K,
                          Source));
         end loop;
      else
         for Pred in 1 .. Self.Count loop
            if Epsilon_Edge
                 (Self, Pred, Source, Offset = 0, Offset = Text'Length)
              and then Epsilon_Reach
                         (Self,
                          Seeds,
                          Offset = 0,
                          Offset = Text'Length,
                          Pred,
                          Epsilon_Steps - 1)
            then
               pragma
                 Assert
                   (Fragment_Path
                      (Image (Self.Code, Self.Classes),
                       Pred,
                       Stop,
                       Text,
                       Offset,
                       Last,
                       Fuel + 1));
               Lemma_Reach_Prepend
                 (Self,
                  Pred,
                  Stop,
                  Text,
                  Whole,
                  Offset,
                  Last,
                  Epsilon_Steps - 1,
                  Fuel + 1,
                  First,
                  Total_Fuel);
               return;
            end if;
            pragma
              Loop_Invariant
                (for all K in 1 .. Pred =>
                   not (Epsilon_Edge
                          (Self, K, Source, Offset = 0, Offset = Text'Length)
                        and then Epsilon_Reach
                                   (Self,
                                    Seeds,
                                    Offset = 0,
                                    Offset = Text'Length,
                                    K,
                                    Epsilon_Steps - 1)));
         end loop;
      end if;
      First := 0;
      Total_Fuel := 0;
      pragma Assert (False);
   end Lemma_Reach_Prepend;

   function NFA_Accepts
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   is (Self.Valid
       and then (if Whole
                 then
                   Accepting
                     (Self, Model_States (Self, Text, Whole, Text'Length))
                 else
                   (for some Offset in 0 .. Text'Length =>
                      Accepting
                        (Self, Model_States (Self, Text, Whole, Offset)))));

   procedure Lemma_Model_Entry
     (Self : Program; Text : String; Whole : Boolean; Offset : Natural)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Offset <= Text'Length
       and then (not Whole or Offset = 0),
     Post  => Model_States (Self, Text, Whole, Offset) (Self.Start)
   is
   begin
      if Offset = 0 then
         Lemma_Model_Closure_Properties
           (Self, Model_Start (Self), True, Text'Length = 0);
      else
         Lemma_Model_Closure_Properties
           (Self,
            Model_Step
              (Self,
               Model_States (Self, Text, Whole, Offset - 1),
               Text (Text'First + (Offset - 1)),
               not Whole),
            False,
            Offset = Text'Length);
      end if;
   end Lemma_Model_Entry;

   procedure Lemma_Path_Accepts
     (Self        : Program;
      Stop        : Live_State;
      Text        : String;
      Whole       : Boolean;
      First, Last : Natural;
      Fuel        : Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Stop <= Self.Count
       and then Self.Code (Stop).Op = Accept_State
       and then First <= Last
       and then Last <= Text'Length
       and then (if Whole then First = 0 and Last = Text'Length)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Self.Start,
                   Stop,
                   Text,
                   First,
                   Last,
                   Fuel),
     Post  =>
       NFA_Accepts (Self, Text, Whole)
       and (if Whole then Full_Match (Self, Text) else Search (Self, Text))
   is
   begin
      Lemma_Model_Entry (Self, Text, Whole, First);
      Lemma_Path_States
        (Self, Self.Start, Stop, Text, Whole, First, Last, Fuel);
      pragma Assert (Accepting (Self, Model_States (Self, Text, Whole, Last)));
   end Lemma_Path_Accepts;

   procedure Lemma_Accepts_Path
     (Self        : Program;
      Text        : String;
      Whole       : Boolean;
      First, Last : out Natural;
      Stop        : out Live_State;
      Fuel        : out Path_Steps)
   with
     Ghost => Static,
     Pre   => Internal_Valid (Self) and then NFA_Accepts (Self, Text, Whole),
     Post  =>
       Stop <= Self.Count
       and then Self.Code (Stop).Op = Accept_State
       and then First <= Last
       and then Last <= Text'Length
       and then (if Whole then First = 0 and Last = Text'Length)
       and then Fuel <= Reverse_Budget (Self, Last, Self.Count)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Self.Start,
                   Stop,
                   Text,
                   First,
                   Last,
                   Fuel)
   is
   begin
      for Offset in 0 .. Text'Length loop
         if not Whole or else Offset = Text'Length then
            for Id in 1 .. Self.Count loop
               if Self.Code (Id).Op = Accept_State
                 and then Model_States (Self, Text, Whole, Offset) (Id)
               then
                  Lemma_Model_Seeds (Self, Text, Whole, Offset);
                  Lemma_Reach_Prepend
                    (Self,
                     Id,
                     Id,
                     Text,
                     Whole,
                     Offset,
                     Offset,
                     Self.Count,
                     0,
                     First,
                     Fuel);
                  Stop := Id;
                  Last := Offset;
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all K in 1 .. Id =>
                      not (Self.Code (K).Op = Accept_State
                           and then Model_States (Self, Text, Whole, Offset)
                                      (K)));
            end loop;
         end if;
         pragma
           Loop_Invariant
             (for all K in 0 .. Offset =>
                (if not Whole or K = Text'Length
                 then
                   not Accepting (Self, Model_States (Self, Text, Whole, K))));
      end loop;
      First := 0;
      Last := 0;
      Stop := 1;
      Fuel := 0;
      pragma Assert (False);
   end Lemma_Accepts_Path;

   procedure Tree_Match_Span
     (Nodes       : Tree;
      Root        : Live_Node;
      Text        : String;
      Whole       : Boolean;
      First, Last : out Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes) and then Tree_Accepts (Nodes, Root, Text, Whole),
     Post  =>
       First <= Last
       and then Last <= Text'Length
       and then (if Whole then First = 0 and Last = Text'Length)
       and then Matches (Nodes, Root, Text, First, Last)
   is
   begin
      if Whole then
         First := 0;
         Last := Text'Length;
         return;
      end if;
      for F in 0 .. Text'Length loop
         if (for some L in F .. Text'Length =>
               Matches (Nodes, Root, Text, F, L))
         then
            for L in F .. Text'Length loop
               if Matches (Nodes, Root, Text, F, L) then
                  First := F;
                  Last := L;
                  return;
               end if;
               pragma
                 Loop_Invariant
                   (for all K in F .. L =>
                      not Matches (Nodes, Root, Text, F, K));
            end loop;
            pragma Assert (False);
         end if;
         pragma
           Loop_Invariant
             (for all K in 0 .. F =>
                not (for some L in K .. Text'Length =>
                       Matches (Nodes, Root, Text, K, L)));
      end loop;
      First := 0;
      Last := 0;
      pragma Assert (False);
   end Tree_Match_Span;

   --  These premises are precisely the successful Compile_Tree guarantees.
   procedure Lemma_Compiler_Correct
     (Nodes : Tree;
      Root  : Live_Node;
      Self  : Program;
      Text  : String;
      Whole : Boolean)
   is
      First, Last : Natural;
      Stop        : Live_State;
      Fuel        : Big_Integer;
   begin
      if NFA_Accepts (Self, Text, Whole) then
         Lemma_Accepts_Path (Self, Text, Whole, First, Last, Stop, Fuel);
         Lemma_Shape_Closed
           (Nodes,
            Root,
            Image (Self.Code, Self.Classes),
            1,
            Self.Count,
            1,
            Self.Start);
         pragma Assert (Stop = 1);
         Lemma_Shape_Sound
           (Nodes,
            Root,
            Image (Self.Code, Self.Classes),
            1,
            Self.Count,
            1,
            Self.Start,
            Text,
            First,
            Last,
            Fuel);
         pragma
           Assert
             (for some L in First .. Text'Length =>
                Matches (Nodes, Root, Text, First, L));
      elsif Tree_Accepts (Nodes, Root, Text, Whole) then
         Tree_Match_Span (Nodes, Root, Text, Whole, First, Last);
         Lemma_Shape_Complete
           (Nodes,
            Root,
            Image (Self.Code, Self.Classes),
            1,
            Self.Count,
            1,
            Self.Start,
            Text,
            First,
            Last,
            Fuel);
         Lemma_Path_Accepts (Self, 1, Text, Whole, First, Last, Fuel);
      end if;
   end Lemma_Compiler_Correct;

   --  Apply the theorem to the actual compiler for an arbitrary supplied text.
   procedure Compile_Tree_For_Text
     (Nodes  : Tree;
      Root   : Live_Node;
      Text   : String;
      Whole  : Boolean;
      Result : out Program;
      Status : out Compile_Status) is
   begin
      Compile_Tree (Nodes, Root, Result, Status);
      if Status = Success then
         Lemma_Compiler_Correct (Nodes, Root, Result, Text, Whole);
      end if;
   end Compile_Tree_For_Text;

   --  With no surviving continuation, a byte outside the interior start set
   --  leaves only the next restart. The final boundary is still closed with
   --  At_Last = True, so end anchors are never skipped.
   procedure Lemma_Skip_One
     (Self : Program; Text : String; Offset : Natural; Seeds : State_Set)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Offset > 0
       and then Offset < Text'Length
       and then not Accepting (Self, Model_States (Self, Text, False, 0))
       and then (for all K in 1 .. Self.Count =>
                   not Consumes_To
                         (Self,
                          Model_States (Self, Text, False, 0),
                          Text (Text'First + Offset),
                          K,
                          Self.Code (K).Next_1.Id))
       and then (for all Id in 1 .. Self.Count =>
                   Seeds (Id) = (Id = Self.Start))
       and then Model_States (Self, Text, False, Offset)
                = Model_Closure (Self, Seeds, False, False),
     Post  =>
       not Accepting (Self, Model_States (Self, Text, False, Offset))
       and then Model_States (Self, Text, False, Offset + 1)
                = Model_Closure (Self, Seeds, False, Offset + 1 = Text'Length)
   is
      Before  : constant State_Set := Model_States (Self, Text, False, Offset);
      After   : constant State_Set :=
        Model_Step (Self, Before, Text (Text'First + Offset), True);
      Restart : constant State_Set := Model_States (Self, Text, False, 0);
   begin
      Lemma_Model_Closure_Properties (Self, Model_Start (Self), True, False);
      pragma Assert (Epsilon_Closed (Self, Restart, False, False));
      Lemma_Closed_Reach (Self, Seeds, Restart, False, False, Self.Count);
      pragma
        Assert
          (for all Id in 1 .. Self.Count =>
             (if Before (Id) then Restart (Id)));
      pragma
        Assert
          (for all Source in 1 .. Self.Count =>
             not (Before (Source)
                  and then Self.Code (Source).Op = Consume
                  and then Matches_Byte
                             (Self.Classes,
                              Self.Code (Source).Arg,
                              Text (Text'First + Offset))));
      pragma Assert (for all Id in 1 .. Self.Count => After (Id) = Seeds (Id));
      Lemma_Reach_Live_Equal
        (Self, After, Seeds, False, Offset + 1 = Text'Length, Self.Count);
   end Lemma_Skip_One;

   --  Follow one path while the next byte rules out all but one branch.
   --  An ambiguous split or exhausted step budget sends the entire match
   --  to the general simulator, including the original starting boundary.
   type Decision is (Reject, Simulate, Accept_Input);

   --  At a non-final boundary a nested choice can only lead to a
   --  matching consume, a start assertion or an early acceptance.
   --  Stop at a fixed depth so even nullable loops have bounded cost.
   function Can_Start_With
     (Self  : Program;
      Id    : State_Id;
      Byte  : Character;
      Whole : Boolean;
      Depth : Natural) return Boolean
   is (Id /= 0
       and then (case Self.Code (Id).Op is
                   when Consume       =>
                     Matches_Byte (Self.Classes, Self.Code (Id).Arg, Byte),
                   when Split         =>
                     Depth = 0
                     or else Can_Start_With
                               (Self,
                                Self.Code (Id).Next_1.Id,
                                Byte,
                                Whole,
                                Depth - 1)
                     or else Can_Start_With
                               (Self,
                                Next_2 (Self.Code (Id)),
                                Byte,
                                Whole,
                                Depth - 1),
                   when Accept_State  => not Whole,
                   when At_Start      => True,
                   when At_End | Dead => False))
   with
     Pre                =>
       (Static => Links_Valid (Self) and then Id <= Self.Count),
     Subprogram_Variant => (Decreases => Depth);

   function First_Step
     (Self   : Program;
      Id     : State_Id;
      Text   : String;
      Offset : Natural;
      Whole  : Boolean) return Boolean
   is (Id /= 0
       and then (case Self.Code (Id).Op is
                   when Consume      =>
                     Offset < Text'Length
                     and then Matches_Byte
                                (Self.Classes,
                                 Self.Code (Id).Arg,
                                 Text (Text'First + Offset)),
                   when At_Start     => Offset = 0,
                   when At_End       => Offset = Text'Length,
                   when Accept_State => not Whole or else Offset = Text'Length,
                   when Split        =>
                     Offset = Text'Length
                     or else Can_Start_With
                               (Self,
                                Id,
                                Text (Text'First + Offset),
                                Whole,
                                3),
                   when Dead         => False))
   with
     Inline,
     Pre =>
       (Static =>
          Links_Valid (Self)
          and then Id <= Self.Count
          and then Offset <= Text'Length);

   --  Look through the first split even at the final boundary.
   --  Keeping Can_Enter and Can_Follow out of line avoids multiple
   --  copies of the operand decoder in Try_At.
   function Can_Enter
     (Self   : Program;
      Id     : State_Id;
      Text   : String;
      Offset : Natural;
      Whole  : Boolean) return Boolean
   is (if Id /= 0 and then Self.Code (Id).Op = Split
       then
         First_Step (Self, Self.Code (Id).Next_1.Id, Text, Offset, Whole)
         or else First_Step
                   (Self, Next_2 (Self.Code (Id)), Text, Offset, Whole)
       else First_Step (Self, Id, Text, Offset, Whole))
   with
     No_Inline,
     Pre =>
       (Static =>
          Links_Valid (Self)
          and then Id <= Self.Count
          and then Offset <= Text'Length);

   --  The forward invariant is reachability in Model_States. In the other
   --  direction, keep the unused suffix of one accepting path, if any.
   type Path_Witness is record
      First, Last : Natural;
      Stop        : Live_State;
      Fuel        : Path_Steps := 0;
   end record
   with Ghost => Static;

   function Entry_For (Self : Program; Whole : Boolean) return Live_State
   is (if Whole then Self.Start else Self.Restart.Id)
   with Inline, Pre => (Static => Internal_Valid (Self) and then Self.Valid);

   --  A search only needs one accepting path. Among the suffixes
   --  that can start at the entry instruction, keep the latest one.
   --  Its path cannot take a back edge to the entry after a byte step.
   procedure Lemma_No_Return
     (Code      : Code_Array;
      PC        : Live_State;
      Text      : String;
      W         : Path_Witness;
      Offset    : Natural;
      Remaining : Path_Steps;
      Required  : Boolean)
   with
     Ghost => Static,
     Pre   =>
       W.Last <= Text'Length
       and then (if Required
                 then
                   W.First < Offset
                   and then Offset <= W.Last
                   and then Remaining > 0
                   and then Remaining <= W.Fuel
                   and then not Fragment_Path
                                  (Code,
                                   PC,
                                   W.Stop,
                                   Text,
                                   Offset,
                                   W.Last,
                                   W.Fuel)),
     Post  =>
       (if Required
        then
          not Fragment_Path
                (Code, PC, W.Stop, Text, Offset, W.Last, Remaining - 1))
   is
   begin
      if Required then
         Lemma_Path_Monotone
           (Code, PC, W.Stop, Text, Offset, W.Last, Remaining - 1, W.Fuel);
      end if;
   end Lemma_No_Return;

   function Latest_Start
     (Code        : Code_Array;
      PC, Stop    : Live_State;
      Text        : String;
      First, Last : Natural;
      Fuel        : Path_Steps) return Natural
   with
     Ghost => Static,
     Pre   =>
       First <= Last
       and then Last <= Text'Length
       and then Fragment_Path (Code, PC, Stop, Text, First, Last, Fuel),
     Post  =>
       Latest_Start'Result in First .. Last
       and then Fragment_Path
                  (Code, PC, Stop, Text, Latest_Start'Result, Last, Fuel)
       and then (if PC /= Stop and then Code (PC).Op = Consume
                 then
                   Latest_Start'Result < Last
                   and then Code (PC).Bytes
                              (Text (Text'First + Latest_Start'Result)))
       and then (for all I in Latest_Start'Result .. Last =>
                   (if I > Latest_Start'Result
                    then
                      not Fragment_Path (Code, PC, Stop, Text, I, Last, Fuel)))
   is
   begin
      for I in reverse First .. Last loop
         if Fragment_Path (Code, PC, Stop, Text, I, Last, Fuel) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (for all J in I .. Last =>
                not Fragment_Path (Code, PC, Stop, Text, J, Last, Fuel));
      end loop;
      return First;
   end Latest_Start;

   function Witness
     (Self     : Program;
      Text     : String;
      Whole    : Boolean;
      Original : Boolean := False) return Path_Witness
   with
     Ghost => Static,
     Pre   => Internal_Valid (Self) and then Self.Valid,
     Post  =>
       (declare
          W  : constant Path_Witness := Witness'Result;
          PC : constant Live_State := Entry_For (Self, Whole or Original);
        begin
          W.First <= W.Last
          and then W.Last <= Text'Length
          and then W.Stop <= Self.Count
          and then (if NFA_Accepts (Self, Text, Whole)
                    then
                      Self.Code (W.Stop).Op = Accept_State
                      and then (if Whole then W.Last = Text'Length)
                      and then (if not Whole and then not Original
                                then
                                  (for all I in W.First .. W.Last =>
                                     (if I > W.First
                                      then
                                        not Fragment_Path
                                              (Image (Self.Code, Self.Classes),
                                               PC,
                                               W.Stop,
                                               Text,
                                               I,
                                               W.Last,
                                               W.Fuel))))
                      and then (if Whole or else Self.Code (PC).Op = At_Start
                                then W.First = 0)
                      and then (if Self.Code (PC).Op = At_End
                                then W.First = Text'Length)
                      and then (if Self.Code (PC).Op = Consume
                                then
                                  W.First < Text'Length
                                  and then Matches_Byte
                                             (Self.Classes,
                                              Self.Code (PC).Arg,
                                              Text (Text'First + W.First)))
                      and then Fragment_Path
                                 (Image (Self.Code, Self.Classes),
                                  PC,
                                  W.Stop,
                                  Text,
                                  W.First,
                                  W.Last,
                                  W.Fuel)))
   is
      W  : Path_Witness;
      PC : constant Live_State := Entry_For (Self, Whole or Original);
   begin
      if NFA_Accepts (Self, Text, Whole) then
         Lemma_Accepts_Path
           (Self, Text, Whole, W.First, W.Last, W.Stop, W.Fuel);
         if not Original
           and then not Whole
           and then Self.Restart.Id /= Self.Start
         then
            --  Drop the prefix at the compulsory instruction. This
            --  can itself be a choice, as in .*(cat|dog).
            declare
               K      : constant Live_State := Self.Restart.Id;
               Cut    : Natural;
               Prefix : Big_Integer;
            begin
               pragma Assert (W.Stop < K);
               pragma Assert (Fragment_Closed (Self, K, K));
               Lemma_Path_Decompose
                 (Image (Self.Code, Self.Classes),
                  Self.Count,
                  K,
                  Self.Start,
                  K,
                  W.Stop,
                  Text,
                  W.First,
                  W.Last,
                  W.Fuel,
                  Cut,
                  Prefix);
               pragma Assert (Prefix < W.Fuel);
               if Self.Code (K).Op = Consume then
                  pragma Assert (Cut < W.Last);
                  pragma
                    Assert
                      (Matches_Byte
                         (Self.Classes,
                          Self.Code (K).Arg,
                          Text (Text'First + Cut)));
               end if;
               W.First := Cut;
               W.Fuel := W.Fuel - Prefix;
            end;
         end if;
         pragma
           Assert
             (Fragment_Path
                (Image (Self.Code, Self.Classes),
                 PC,
                 W.Stop,
                 Text,
                 W.First,
                 W.Last,
                 W.Fuel));
         if not Whole and then not Original then
            W.First :=
              Latest_Start
                (Image (Self.Code, Self.Classes),
                 PC,
                 W.Stop,
                 Text,
                 W.First,
                 W.Last,
                 W.Fuel);
            if Self.Code (PC).Op = Consume then
               pragma Assert (PC /= W.Stop);
               pragma Assert (W.First < W.Last);
               pragma
                 Assert
                   (Matches_Byte
                      (Self.Classes,
                       Self.Code (PC).Arg,
                       Text (Text'First + W.First)));
            end if;
         end if;
         return W;
      else
         return (0, 0, 1, 0);
      end if;
   end Witness;

   procedure Lemma_Start_Byte
     (Self   : Program;
      Id     : State_Id;
      Text   : String;
      Offset : Natural;
      Whole  : Boolean;
      Last   : Natural;
      Stop   : Live_State;
      Fuel   : Path_Steps;
      Depth  : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Depth),
     Pre                =>
       Links_Valid (Self)
       and then Id <= Self.Count
       and then Stop <= Self.Capacity
       and then Self.Code (Stop).Op = Accept_State
       and then Offset < Text'Length
       and then Offset <= Last
       and then Last <= Text'Length
       and then (if Whole then Last = Text'Length)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Id,
                   Stop,
                   Text,
                   Offset,
                   Last,
                   Fuel),
     Post               =>
       Can_Start_With (Self, Id, Text (Text'First + Offset), Whole, Depth)
   is
   begin
      pragma Assert (Id /= 0);
      if Self.Code (Id).Op = Split and then Depth > 0 then
         pragma Assert (Fuel > 0);
         if Fragment_Path
              (Image (Self.Code, Self.Classes),
               Self.Code (Id).Next_1.Id,
               Stop,
               Text,
               Offset,
               Last,
               Fuel - 1)
         then
            Lemma_Start_Byte
              (Self,
               Self.Code (Id).Next_1.Id,
               Text,
               Offset,
               Whole,
               Last,
               Stop,
               Fuel - 1,
               Depth - 1);
         else
            Lemma_Start_Byte
              (Self,
               Next_2 (Self.Code (Id)),
               Text,
               Offset,
               Whole,
               Last,
               Stop,
               Fuel - 1,
               Depth - 1);
         end if;
      end if;
   end Lemma_Start_Byte;

   procedure Lemma_First_Step
     (Self            : Program;
      Id              : State_Id;
      Text            : String;
      Offset          : Natural;
      Whole, Required : Boolean;
      Last            : Natural;
      Stop            : Live_State;
      Fuel            : Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Links_Valid (Self)
       and then Id <= Self.Count
       and then Stop <= Self.Capacity
       and then Offset <= Text'Length
       and then (if Required
                 then
                   Self.Code (Stop).Op = Accept_State
                   and then Offset <= Last
                   and then Last <= Text'Length
                   and then Fuel > 0
                   and then (if Whole then Last = Text'Length)),
     Post  =>
       (if Required
          and then Fragment_Path
                     (Image (Self.Code, Self.Classes),
                      Id,
                      Stop,
                      Text,
                      Offset,
                      Last,
                      Fuel - 1)
        then First_Step (Self, Id, Text, Offset, Whole))
   is
   begin
      if Required
        and then Offset < Text'Length
        and then Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Id,
                    Stop,
                    Text,
                    Offset,
                    Last,
                    Fuel - 1)
      then
         Lemma_Start_Byte
           (Self, Id, Text, Offset, Whole, Last, Stop, Fuel - 1, 3);
      end if;
   end Lemma_First_Step;

   procedure Lemma_Can_Enter
     (Self            : Program;
      Id              : State_Id;
      Text            : String;
      Offset          : Natural;
      Whole, Required : Boolean;
      Last            : Natural;
      Stop            : Live_State;
      Fuel            : Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Links_Valid (Self)
       and then Id <= Self.Count
       and then Stop <= Self.Capacity
       and then Offset <= Text'Length
       and then (if Required
                 then
                   Self.Code (Stop).Op = Accept_State
                   and then Offset <= Last
                   and then Last <= Text'Length
                   and then Fuel > 0
                   and then (if Whole then Last = Text'Length)),
     Post  =>
       (if Required
          and then Fragment_Path
                     (Image (Self.Code, Self.Classes),
                      Id,
                      Stop,
                      Text,
                      Offset,
                      Last,
                      Fuel - 1)
        then Can_Enter (Self, Id, Text, Offset, Whole))
   is
   begin
      if Required
        and then Id /= 0
        and then Self.Code (Id).Op = Split
        and then Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Id,
                    Stop,
                    Text,
                    Offset,
                    Last,
                    Fuel - 1)
      then
         Lemma_First_Step
           (Self,
            Self.Code (Id).Next_1.Id,
            Text,
            Offset,
            Whole,
            True,
            Last,
            Stop,
            Fuel - 1);
         Lemma_First_Step
           (Self,
            Next_2 (Self.Code (Id)),
            Text,
            Offset,
            Whole,
            True,
            Last,
            Stop,
            Fuel - 1);
      else
         Lemma_First_Step
           (Self, Id, Text, Offset, Whole, Required, Last, Stop, Fuel);
      end if;
   end Lemma_Can_Enter;

   function Word_Loop (R : Repeat_Block) return Boolean
   is (R.Head > R.Tail
       and then R.Head - R.Tail = 1
       and then R.Atom > R.Head
       and then R.Atom - R.Head > 1)
   with Inline;

   --  Count backwards from the fixed end of the word loop. The
   --  remainder gives the boundary in the descending instruction
   --  sequence. Zero corresponds to the split between whole words.
   function Phase (R : Repeat_Block; Length : Natural) return Live_State
   is (R.Head + (Length mod (R.Atom - R.Head)))
   with
     Ghost => Static,
     Pre   => Word_Loop (R) and then R.Head /= 0,
     Post  => Phase'Result in R.Head .. R.Atom - 1;

   --  Moving one byte wraps precisely when the remaining length
   --  is a multiple of the word width. Prove this separately from
   --  the translation between remainders and instruction numbers.
   procedure Lemma_Remainder_Step (Length, Size : Positive)
   with
     Ghost => Static,
     Post  =>
       (Length - 1) mod Size + 1
       = (if Length mod Size = 0 then Size else Length mod Size)
   is
   begin
      null;
   end Lemma_Remainder_Step;

   procedure Lemma_Phase (R : Repeat_Block; Length : Positive)
   with
     Ghost => Static,
     Pre   => Word_Loop (R) and then R.Head /= 0,
     Post  =>
       Phase (R, Length - 1) + 1
       = (if Phase (R, Length) = R.Head then R.Atom else Phase (R, Length))
   is
   begin
      Lemma_Remainder_Step (Length, R.Atom - R.Head);
   end Lemma_Phase;

   --  A nonempty suffix on a word boundary has room for the
   --  complete next word, even for a symbolic instruction budget.
   procedure Lemma_Whole_Word (Length, Size : Positive)
   with Ghost => Static, Pre => Length mod Size = 0, Post => Length >= Size
   is
   begin
      pragma Assert (if Length < Size then Length mod Size = Length);
   end Lemma_Whole_Word;

   function Word_Byte
     (Self : Program; R : Repeat_Block; Text : String; I, Last : Natural)
      return Boolean
   is (Matches_Byte
         (Self.Classes,
          Self.Code (Phase (R, (Last - I) - 1) + 1).Arg,
          Text (Text'First + I)))
   with
     Ghost => Static,
     Pre   =>
       Word_Loop (R)
       and then R.Head /= 0
       and then R.Atom <= Self.Capacity
       and then I < Last
       and then Last <= Text'Length;

   function Word_Fits
     (Self        : Program;
      R           : Repeat_Block;
      PC          : Live_State;
      Text        : String;
      First, Last : Natural) return Boolean
   is (Phase (R, Last - First) = PC
       and then (for all I in First .. Last - 1 =>
                   Word_Byte (Self, R, Text, I, Last)))
   with
     Ghost => Static,
     Pre   =>
       Word_Loop (R)
       and then R.Head /= 0
       and then R.Atom <= Self.Capacity
       and then First <= Last
       and then Last <= Text'Length;

   procedure Lemma_Word_Step
     (Self        : Program;
      R           : Repeat_Block;
      PC          : Live_State;
      Atom        : Positive;
      Text        : String;
      First, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Word_Loop (R)
       and then R.Head /= 0
       and then R.Atom <= Self.Capacity
       and then PC in R.Head .. R.Atom - 1
       and then Atom = (if PC = R.Head then R.Atom else PC)
       and then First < Last
       and then Last <= Text'Length,
     Post  =>
       Word_Fits (Self, R, PC, Text, First, Last)
       = (Matches_Byte
            (Self.Classes, Self.Code (Atom).Arg, Text (Text'First + First))
          and then Word_Fits (Self, R, Atom - 1, Text, First + 1, Last))
   is
   begin
      Lemma_Phase (R, Last - First);
      pragma
        Assert
          ((Phase (R, Last - First) = PC)
             = (Phase (R, (Last - First) - 1) + 1 = Atom));
      pragma
        Assert
          (if Phase (R, Last - First) = PC
             then
               Word_Byte (Self, R, Text, First, Last)
               = Matches_Byte
                   (Self.Classes,
                    Self.Code (Atom).Arg,
                    Text (Text'First + First)));
   end Lemma_Word_Step;

   procedure Lemma_Period (Length, Size : Positive)
   with
     Ghost => Static,
     Pre   => Length >= Size,
     Post  => (Length - Size) mod Size = Length mod Size
   is
   begin
      null;
   end Lemma_Period;

   --  After testing one whole word, an exact repetition of its
   --  bytes satisfies every following byte test.
   procedure Lemma_Same_Bytes
     (Self             : Program;
      R                : Repeat_Block;
      Text             : String;
      First, Pos, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Word_Loop (R)
       and then R.Head /= 0
       and then R.Atom <= Self.Capacity
       and then First < Pos
       and then Pos < Last
       and then Last <= Text'Length
       and then Pos - First = R.Atom - R.Head
       and then (for all J in First .. Pos - 1 =>
                   Word_Byte (Self, R, Text, J, Last))
       and then (for all J in Pos .. Last - 1 =>
                   Text (Text'First + J)
                   = Text (Text'First + (J - (Pos - First)))),
     Post  =>
       (for all J in First .. Last - 1 => Word_Byte (Self, R, Text, J, Last))
   is
      D : constant Positive := Pos - First;
   begin
      for J in Pos .. Last - 1 loop
         pragma
           Loop_Invariant
             (for all I in First .. J - 1 =>
                Word_Byte (Self, R, Text, I, Last));
         pragma Assert (Word_Byte (Self, R, Text, J - D, Last));
         Lemma_Period ((Last - (J - D)) - 1, D);
         pragma
           Assert
             (Phase (R, (Last - J) - 1) = Phase (R, (Last - (J - D)) - 1));
         pragma Assert (Word_Byte (Self, R, Text, J, Last));
      end loop;
   end Lemma_Same_Bytes;

   function At_Boundary (R : Repeat_Block; PC : Live_State) return Boolean
   is (PC in R.Bottom .. R.Tail
       or else (Word_Loop (R) and then PC in R.Head .. R.Atom - 1)
       or else (PC in R.Tail + 1 .. R.Head
                and then (PC = R.Head or else (PC - R.Tail) mod 2 = 0)))
   with Ghost => Static, Pre => R.Tail < R.Head;

   --  A fixed right boundary leaves just one split point. The suffix reads
   --  in descending instruction order and ends at the final byte of Text.
   function Fits
     (Self  : Program;
      R     : Repeat_Block;
      PC    : Live_State;
      Text  : String;
      First : Natural) return Boolean
   is (declare
         Tail  : constant State_Id := State_Id'Min (PC, R.Tail);
         Width : constant Natural := Tail - R.Bottom;
       begin
         Width <= Text'Length - First
         and then (if PC <= R.Tail
                   then First = Text'Length - Width
                   elsif Word_Loop (R)
                   then
                     Word_Fits (Self, R, PC, Text, First, Text'Length - Width)
                   else
                     (R.Head = R.Tail + 1
                      or else (Text'Length - Width) - First
                              <= (PC - R.Tail) / 2)
                     and then (for all I in
                                 First .. (Text'Length - Width) - 1 =>
                                 Matches_Byte
                                   (Self.Classes,
                                    Self.Code (R.Atom).Arg,
                                    Text (Text'First + I))))
         and then (for all I in R.Bottom + 1 .. Tail =>
                     Matches_Byte
                       (Self.Classes,
                        Self.Code (I).Arg,
                        Text (Text'Last - ((I - R.Bottom) - 1)))))
   with
     Ghost => Static,
     Pre   =>
       Valid_Block (Self, R)
       and then At_Boundary (R, PC)
       and then First <= Text'Length;

   --  Return the first byte outside a literal run. Scan full blocks
   --  before locating the exact mismatch in the last one.
   function Run_End
     (Text : String; First, Last : Natural; Byte : Character) return Natural
   with
     Inline,
     Global => null,
     Pre    => (Static => First <= Last and then Last <= Text'Length),
     Post   =>
       (Static =>
          Run_End'Result in First .. Last
          and then (for all J in First .. Run_End'Result - 1 =>
                      Text (Text'First + J) = Byte)
          and then (if Run_End'Result < Last
                    then Text (Text'First + Run_End'Result) /= Byte))
   is
      K : Natural := First;
   begin
      if Last - First >= 32 then
         declare
            Block : constant String (1 .. 32) := [others => Byte];
         begin
            loop
               pragma Loop_Variant (Increases => K);
               pragma Loop_Invariant (K in First .. Last - Block'Length);
               pragma
                 Loop_Invariant
                   (Static =>
                      (for all I in First .. K - 1 =>
                         Text (Text'First + I) = Byte));
               declare
                  Start : constant Positive := Text'First + K;
                  Part  : String renames
                    Text (Start .. Start + (Block'Length - 1));
               begin
                  pragma
                    Assert
                      (Static =>
                         (Part = Block)
                         = (for all I in K .. K + (Block'Length - 1) =>
                              Text (Text'First + I) = Byte));
                  exit when Part /= Block;
               end;
               if K = Last - Block'Length then
                  return Last;
               end if;
               K := Natural'Min (K + Block'Length, Last - Block'Length);
            end loop;
         end;
      end if;
      for I in K .. Last - 1 loop
         if Text (Text'First + I) /= Byte then
            return I;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all J in First .. I => Text (Text'First + J) = Byte));
      end loop;
      return Last;
   end Run_End;

   function All_Equal
     (Text : String; First, Last : Natural; Byte : Character) return Boolean
   is (Run_End (Text, First, Last, Byte) = Last)
   with
     Inline,
     Global => null,
     Pre    => (Static => First <= Last and then Last <= Text'Length),
     Post   =>
       (Static =>
          All_Equal'Result
          = (for all J in First .. Last - 1 => Text (Text'First + J) = Byte));

   All_Bytes : constant Byte_Set := [others => True];

   --  Pay for the expanded table on the stack only when scanning a long
   --  run. A byte lookup then replaces a variable bit extraction. Use
   --  absolute indices so the caller need not build a slice descriptor.
   function All_Members
     (Text : String; Set : Byte_Set; First, Last : Positive) return Boolean
   with
     No_Inline,
     Global => null,
     Pre    =>
       (Static => First in Text'Range and then Last in First .. Text'Last),
     Post   =>
       (Static =>
          All_Members'Result = (for all I in First .. Last => Set (Text (I))))
   is
      Part    : String renames Text (First .. Last);
      type Lookup is array (Character) of Boolean;
      Matches : constant Lookup := [for B in Character => Set (B)];
   begin
      for I in Part'Range loop
         if not Matches (Part (I)) then
            return False;
         end if;
         pragma
           Loop_Invariant
             (Static => (for all J in First .. I => Set (Text (J))));
      end loop;
      return True;
   end All_Members;

   function Match_Word
     (Self : Program; R : Repeat_Block; Text : String; First, Last : Natural)
      return Boolean
   with
     Inline,
     Global => null,
     Pre    =>
       (Static =>
          Valid_Block (Self, R)
          and then Word_Loop (R)
          and then First < Last
          and then Last <= Text'Length),
     Post   =>
       (Static =>
          Match_Word'Result = Word_Fits (Self, R, R.Head, Text, First, Last))
   is
      Size : constant Positive := R.Atom - R.Head;
      Pos  : Natural := First;
   begin
      if (Last - First) mod Size /= 0 then
         pragma Assert (Static => Phase (R, Last - First) /= R.Head);
         return False;
      end if;
      pragma Assert (Static => Phase (R, Last - First) = R.Head);
      while Pos < Last loop
         pragma Loop_Invariant (First <= Pos);
         pragma Loop_Invariant (Static => Phase (R, Last - Pos) = R.Head);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in First .. Pos - 1 =>
                   Word_Byte (Self, R, Text, J, Last)));
         pragma Loop_Variant (Increases => Pos);
         Lemma_Whole_Word (Last - Pos, Size);
         for PC in reverse R.Head + 1 .. R.Atom loop
            pragma Loop_Invariant (Pos in First .. Last - 1);
            pragma Loop_Invariant (Pos - Pos'Loop_Entry = R.Atom - PC);
            pragma
              Loop_Invariant
                (Static =>
                   Phase (R, Last - Pos)
                   = (if PC = R.Atom then R.Head else PC));
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in First .. Pos - 1 =>
                      Word_Byte (Self, R, Text, J, Last)));
            Lemma_Phase (R, Last - Pos);
            pragma Assert (Static => Phase (R, (Last - Pos) - 1) + 1 = PC);
            if not Matches_Byte
                     (Self.Classes,
                      Self.Code (PC).Arg,
                      Text (Text'First + Pos))
            then
               pragma
                 Assert (Static => not Word_Byte (Self, R, Text, Pos, Last));
               pragma
                 Assert
                   (Static =>
                      not Word_Fits (Self, R, R.Head, Text, First, Last));
               return False;
            end if;
            pragma Assert (Static => Word_Byte (Self, R, Text, Pos, Last));
            Pos := Pos + 1;
         end loop;
         pragma
           Assert
             (Static =>
                (for all I in First .. Pos - 1 =>
                   Word_Byte (Self, R, Text, I, Last)));
         --  Equal slices one word apart prove the spelling repeats.
         --  Different spellings can still match the same classes.
         if Pos - First = Size
           and then Pos < Last
           and then Text (Text'First + Pos .. Text'First + (Last - 1))
                    = Text
                        (Text'First
                         + First
                         .. Text'First + ((Last - 1) - Size))
         then
            pragma
              Assert
                (Static =>
                   (for all J in Pos .. Last - 1 =>
                      Text (Text'First + J) = Text (Text'First + (J - Size))));
            Lemma_Same_Bytes (Self, R, Text, First, Pos, Last);
            pragma
              Assert
                (Static => Word_Fits (Self, R, R.Head, Text, First, Last));
            return True;
         end if;
      end loop;
      pragma Assert (Static => Pos = Last);
      pragma
        Assert
          (Static =>
             (for all I in First .. Last - 1 =>
                Word_Byte (Self, R, Text, I, Last)));
      return True;
   end Match_Word;

   --  Reject an early mismatch using the packed mask. For a long
   --  run switch to the expanded lookup table after the first 32 bytes.
   function Match_Mask
     (Text : String; Set : Byte_Set; First, Last : Positive) return Boolean
   with
     Inline_Always,
     Global => null,
     Pre    =>
       (Static => First in Text'Range and then Last in First .. Text'Last),
     Post   =>
       (Static =>
          Match_Mask'Result = (for all I in First .. Last => Set (Text (I))))
   is
      Long : constant Boolean := Last - First >= 1_023;
      Stop : constant Positive := (if Long then First + 31 else Last);
   begin
      for I in First .. Stop loop
         if not Set (Text (I)) then
            return False;
         end if;
         pragma
           Loop_Invariant
             (Static => (for all J in First .. I => Set (Text (J))));
      end loop;
      if not Long then
         return True;
      elsif Set = All_Bytes then
         pragma Assert (Static => (for all B in Character => Set (B)));
         return True;
      else
         return All_Members (Text, Set, Stop + 1, Last);
      end if;
   end Match_Mask;

   function Match_Atom
     (Classes     : Class_Array;
      Key         : Operand;
      Text        : String;
      First, Last : Natural) return Boolean
   with
     Inline,
     Global => null,
     Pre    => (Static => First < Last and then Last <= Text'Length),
     Post   =>
       (Static =>
          Match_Atom'Result
          = (for all I in First .. Last - 1 =>
               Matches_Byte (Classes, Key, Text (Text'First + I))))
   is
   begin
      if Key <= 255 then
         return All_Equal (Text, First, Last, Literal (Key));
      elsif Mask (Key) in Classes'Range then
         return
           Match_Mask
             (Text,
              Classes (Mask (Key)),
              Text'First + First,
              Text'First + (Last - 1));
      elsif Wildcard (Key) then
         return True;
      else
         for I in First .. Last - 1 loop
            if not Matches_Byte (Classes, Key, Text (Text'First + I)) then
               return False;
            end if;
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in First .. I =>
                      Matches_Byte (Classes, Key, Text (Text'First + J))));
         end loop;
      end if;
      return True;
   end Match_Atom;

   --  Keep the arithmetic of the word phase and the quantified
   --  byte tests out of the callers.
   procedure Lemma_Empty_Word
     (Self : Program; R : Repeat_Block; Text : String; Last : Natural)
   with
     Ghost => Static,
     Pre   => Valid_Block (Self, R) and then Last <= Text'Length,
     Post  =>
       (if Word_Loop (R) then Word_Fits (Self, R, R.Head, Text, Last, Last))
   is
   begin
      pragma Assert (if Word_Loop (R) then Phase (R, 0) = R.Head);
   end Lemma_Empty_Word;

   function Match_Block
     (Self : Program; R : Repeat_Block; Text : String; First : Natural)
      return Boolean
   with
     Global => null,
     Pre    => (Static => Valid_Block (Self, R) and then First <= Text'Length),
     Post   =>
       (Static => Match_Block'Result = Fits (Self, R, R.Head, Text, First))
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Word_Fits);
      Width : constant Natural := R.Tail - R.Bottom;
   begin
      if Width > Text'Length - First
        or else (R.Head > R.Tail + 1
                 and then (Text'Length - Width) - First
                          > (R.Head - R.Tail) / 2)
      then
         return False;
      end if;
      for I in R.Bottom + 1 .. R.Tail loop
         if not Matches_Byte
                  (Self.Classes,
                   Self.Code (I).Arg,
                   Text (Text'Last - ((I - R.Bottom) - 1)))
         then
            return False;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all K in R.Bottom + 1 .. I =>
                   Matches_Byte
                     (Self.Classes,
                      Self.Code (K).Arg,
                      Text (Text'Last - ((K - R.Bottom) - 1)))));
      end loop;
      declare
         Key  : constant Operand := Self.Code (R.Atom).Arg;
         Last : constant Natural := Text'Length - Width;
      begin
         if First = Last then
            Lemma_Empty_Word (Self, R, Text, First);
            return True;
         elsif Word_Loop (R) then
            return Match_Word (Self, R, Text, First, Last);
         else
            return Match_Atom (Self.Classes, Key, Text, First, Last);
         end if;
      end;
   end Match_Block;

   --  For a single-byte run, either exit to the suffix or consume
   --  one byte and reach the next choice (the same one for a star).
   function Is_Step
     (Self : Program; R : Repeat_Block; PC, Atom, Next : Live_State)
      return Boolean
   is (Atom <= Self.Count
       and then Next <= Self.Count
       and then Self.Code (PC).Op = Split
       and then Self.Code (PC).Next_1.Id = Atom
       and then Next_2 (Self.Code (PC)) = R.Tail
       and then Self.Code (Atom).Op = Consume
       and then Members (Self.Classes, Self.Code (Atom).Arg)
                = Members (Self.Classes, Self.Code (R.Atom).Arg)
       and then Self.Code (Atom).Next_1.Id = Next
       and then At_Boundary (R, Next)
       and then Next >= R.Tail
       and then (if R.Head = R.Tail + 1 then Next = PC else Next = PC - 2))
   with
     Ghost => Static,
     Pre   =>
       Valid_Block (Self, R)
       and then not Word_Loop (R)
       and then PC <= Self.Count;

   procedure Block_Step
     (Self       : Program;
      R          : Repeat_Block;
      PC         : Live_State;
      Atom, Next : out Live_State)
   with
     Ghost => Static,
     Pre   =>
       Valid_Block (Self, R)
       and then not Word_Loop (R)
       and then At_Boundary (R, PC)
       and then PC > R.Tail,
     Post  => Is_Step (Self, R, PC, Atom, Next)
   is
   begin
      if R.Head = R.Tail + 1 then
         Atom := R.Atom;
         Next := PC;
      else
         pragma Assert ((PC - R.Tail) mod 2 = 0);
         Atom := Self.Code (PC).Next_1.Id;
         Next := Self.Code (Atom).Next_1.Id;
         pragma Assert ((Atom - R.Tail) mod 2 = 1);
      end if;
   end Block_Step;

   procedure Lemma_Fits_Step
     (Self           : Program;
      R              : Repeat_Block;
      PC, Atom, Next : Live_State;
      Text           : String;
      First          : Natural)
   with
     Ghost => Static,
     Pre   =>
       Valid_Block (Self, R)
       and then not Word_Loop (R)
       and then At_Boundary (R, PC)
       and then PC > R.Tail
       and then Is_Step (Self, R, PC, Atom, Next)
       and then First < Text'Length
       and then Fits (Self, R, Next, Text, First + 1)
       and then Matches_Byte
                  (Self.Classes,
                   Self.Code (R.Atom).Arg,
                   Text (Text'First + First)),
     Post  => Fits (Self, R, PC, Text, First)
   is
      Last : constant Natural := Text'Length - (R.Tail - R.Bottom);
   begin
      pragma
        Assert
          (for all I in First + 1 .. Last - 1 =>
             Matches_Byte
               (Self.Classes, Self.Code (R.Atom).Arg, Text (Text'First + I)));
   end Lemma_Fits_Step;

   --  Completeness of the length test. Peel a suffix byte, a loop
   --  byte, a bypass or a split/consume pair off an accepting path.
   procedure Lemma_Path_Fits
     (Self        : Program;
      R           : Repeat_Block;
      PC, Stop    : Live_State;
      Text        : String;
      First, Last : Natural;
      Fuel        : Path_Steps)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Fuel),
     Pre                =>
       Valid_Block (Self, R)
       and then At_Boundary (R, PC)
       and then Stop <= Self.Count
       and then Self.Code (Stop).Op = Accept_State
       and then First <= Last
       and then Last <= Text'Length
       and then (Last = Text'Length or else R.Bottom = 2)
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   PC,
                   Stop,
                   Text,
                   First,
                   Last,
                   Fuel),
     Post               => Fits (Self, R, PC, Text, First)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Word_Fits);
      Atom, Next : Live_State;
   begin
      if PC = R.Bottom then
         pragma Assert (First = Text'Length);
      elsif PC <= R.Tail then
         pragma Assert (Self.Code (PC).Op = Consume);
         Lemma_Path_Fits
           (Self,
            R,
            Self.Code (PC).Next_1.Id,
            Stop,
            Text,
            First + 1,
            Last,
            Fuel - 1);
         pragma
           Assert (Text'First + First = Text'Last - ((PC - R.Bottom) - 1));
      elsif Word_Loop (R) then
         pragma Assert (PC in R.Head .. R.Atom - 1);
         if PC = R.Head
           and then Fragment_Path
                      (Image (Self.Code, Self.Classes),
                       R.Tail,
                       Stop,
                       Text,
                       First,
                       Last,
                       Fuel - 1)
         then
            Lemma_Path_Fits
              (Self, R, R.Tail, Stop, Text, First, Last, Fuel - 1);
            pragma Assert (First = Text'Length - (R.Tail - R.Bottom));
            Lemma_Empty_Word (Self, R, Text, First);
         else
            declare
               Remaining : Path_Steps := Fuel;
            begin
               if PC = R.Head then
                  Atom := R.Atom;
                  Remaining := Fuel - 1;
               else
                  Atom := PC;
               end if;
               pragma
                 Assert
                   (Fragment_Path
                      (Image (Self.Code, Self.Classes),
                       Atom,
                       Stop,
                       Text,
                       First,
                       Last,
                       Remaining));
               pragma
                 Assert
                   (Self.Code (Atom).Op = Consume
                      and then Self.Code (Atom).Next_1.Id = Atom - 1);
               Lemma_Path_Fits
                 (Self,
                  R,
                  Self.Code (Atom).Next_1.Id,
                  Stop,
                  Text,
                  First + 1,
                  Last,
                  Remaining - 1);
               Lemma_Word_Step
                 (Self,
                  R,
                  PC,
                  Atom,
                  Text,
                  First,
                  Text'Length - (R.Tail - R.Bottom));
            end;
         end if;
         pragma
           Assert
             (Word_Fits
                (Self, R, PC, Text, First, Text'Length - (R.Tail - R.Bottom)));
      else
         Block_Step (Self, R, PC, Atom, Next);
         if Fragment_Path
              (Image (Self.Code, Self.Classes),
               R.Tail,
               Stop,
               Text,
               First,
               Last,
               Fuel - 1)
         then
            Lemma_Path_Fits
              (Self, R, R.Tail, Stop, Text, First, Last, Fuel - 1);
         else
            pragma
              Assert
                (Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Atom,
                    Stop,
                    Text,
                    First,
                    Last,
                    Fuel - 1));
            Lemma_Path_Fits
              (Self, R, Next, Stop, Text, First + 1, Last, Fuel - 2);
            pragma
              Assert
                (Matches_Byte
                   (Self.Classes,
                    Self.Code (R.Atom).Arg,
                    Text (Text'First + First)));
            Lemma_Fits_Step (Self, R, PC, Atom, Next, Text, First);
         end if;
      end if;
   end Lemma_Path_Fits;

   --  Soundness of the length test. Follow exactly the computed number of
   --  copies and then the suffix, constructing the corresponding path.
   procedure Lemma_Fits_Path
     (Self  : Program;
      R     : Repeat_Block;
      PC    : Live_State;
      Text  : String;
      First : Natural;
      Fuel  : out Path_Steps)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Text'Length - First, Decreases => PC),
     Pre                =>
       Valid_Block (Self, R)
       and then At_Boundary (R, PC)
       and then First <= Text'Length
       and then Fits (Self, R, PC, Text, First),
     Post               =>
       Fragment_Path
         (Image (Self.Code, Self.Classes),
          PC,
          1,
          Text,
          First,
          Text'Length,
          Fuel)
   is
      Atom, Next : Live_State;
   begin
      if PC = R.Bottom then
         Fuel := (if PC = 1 then 0 else 1);
      elsif PC <= R.Tail then
         pragma
           Assert (Text'First + First = Text'Last - ((PC - R.Bottom) - 1));
         pragma
           Assert
             (Matches_Byte
                (Self.Classes, Self.Code (PC).Arg, Text (Text'First + First)));
         Lemma_Fits_Path
           (Self, R, Self.Code (PC).Next_1.Id, Text, First + 1, Fuel);
         Fuel := Fuel + 1;
      elsif Word_Loop (R) then
         pragma Assert (PC in R.Head .. R.Atom - 1);
         if Text'Length - First = R.Tail - R.Bottom then
            pragma Assert (PC = R.Head);
            Lemma_Fits_Path (Self, R, R.Tail, Text, First, Fuel);
            Fuel := Fuel + 1;
         else
            Atom := (if PC = R.Head then R.Atom else PC);
            Lemma_Word_Step
              (Self,
               R,
               PC,
               Atom,
               Text,
               First,
               Text'Length - (R.Tail - R.Bottom));
            pragma
              Assert
                (Self.Code (Atom).Op = Consume
                   and then Self.Code (Atom).Next_1.Id = Atom - 1);
            Lemma_Fits_Path
              (Self, R, Self.Code (Atom).Next_1.Id, Text, First + 1, Fuel);
            pragma
              Assert
                (Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Atom,
                    1,
                    Text,
                    First,
                    Text'Length,
                    Fuel + 1));
            Fuel := (if PC = R.Head then Fuel + 2 else Fuel + 1);
         end if;
      else
         Block_Step (Self, R, PC, Atom, Next);
         if Text'Length - First = R.Tail - R.Bottom then
            Lemma_Fits_Path (Self, R, R.Tail, Text, First, Fuel);
            Fuel := Fuel + 1;
         else
            pragma
              Assert
                (Matches_Byte
                   (Self.Classes,
                    Self.Code (R.Atom).Arg,
                    Text (Text'First + First)));
            Lemma_Fits_Path (Self, R, Next, Text, First + 1, Fuel);
            pragma
              Assert
                (Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Atom,
                    1,
                    Text,
                    First,
                    Text'Length,
                    Fuel + 1));
            Fuel := Fuel + 2;
         end if;
      end if;
   end Lemma_Fits_Path;

   procedure Lemma_Block_Result
     (Self      : Program;
      R         : Repeat_Block;
      Text      : String;
      Whole     : Boolean;
      First     : Natural;
      Required  : Boolean;
      Stop      : Live_State;
      Last      : Natural;
      Remaining : Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Valid_Block (Self, R)
       and then First <= Text'Length
       and then Model_States (Self, Text, Whole, First) (R.Head)
       and then (if Required
                 then
                   Stop <= Self.Count
                   and then Self.Code (Stop).Op = Accept_State
                   and then First <= Last
                   and then Last <= Text'Length
                   and then (Last = Text'Length or else R.Bottom = 2)
                   and then Fragment_Path
                              (Image (Self.Code, Self.Classes),
                               R.Head,
                               Stop,
                               Text,
                               First,
                               Last,
                               Remaining)),
     Post  =>
       (if Required then Fits (Self, R, R.Head, Text, First))
       and then (if Fits (Self, R, R.Head, Text, First)
                 then NFA_Accepts (Self, Text, Whole))
   is
      Fuel : Path_Steps := 0;
   begin
      if Required then
         Lemma_Path_Fits (Self, R, R.Head, Stop, Text, First, Last, Remaining);
      end if;
      if Fits (Self, R, R.Head, Text, First) then
         Lemma_Fits_Path (Self, R, R.Head, Text, First, Fuel);
         Lemma_Path_States
           (Self, R.Head, 1, Text, Whole, First, Text'Length, Fuel);
         pragma
           Assert
             (Accepting (Self, Model_States (Self, Text, Whole, Text'Length)));
      end if;
   end Lemma_Block_Result;

   --  Hoist the class lookup out of the byte loop. Use the actual
   --  string indices here so the last byte may be at Positive'Last.
   function Find_Class
     (Text : String; Start : Natural; Set : Byte_Set) return Natural
   with
     Inline,
     Global => null,
     Pre    => (Static => Start < Text'Length),
     Post   =>
       (Static =>
          Find_Class'Result in Start .. Text'Length
          and then (for all K in Start .. Find_Class'Result - 1 =>
                      not Set (Text (Text'First + K))))
   is
   begin
      for I in Text'First + Start .. Text'Last loop
         if Set (Text (I)) then
            return I - Text'First;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Start .. I - Text'First =>
                   not Set (Text (Text'First + K))));
      end loop;
      return Text'Length;
   end Find_Class;

   function Disjoint_Sets (A, B : Byte_Set) return Boolean
   is ((A and B) = Empty_Bytes)
   with
     Inline,
     Post =>
       (Static =>
          (if Disjoint_Sets'Result
           then (for all C in Character => not (A (C) and B (C)))));

   --  Test a literal without constructing a singleton mask.
   function Disjoint_Bytes
     (Classes : Class_Array; A, B : Operand) return Boolean
   is (if B <= 255
       then not Matches_Byte (Classes, A, Literal (B))
       elsif A <= 255
       then not Matches_Byte (Classes, B, Literal (A))
       else Disjoint_Sets (Members (Classes, A), Members (Classes, B)))
   with
     No_Inline,
     Post =>
       (Static =>
          (if Disjoint_Bytes'Result
           then
             (for all C in Character =>
                not (Matches_Byte (Classes, A, C)
                     and Matches_Byte (Classes, B, C)))));

   --  A loop is forced on every byte in the class if none of them
   --  can start its continuation before the end of the input.
   function Excluded
     (Self : Program; Id : State_Id; Arg : Operand; Whole : Boolean)
      return Boolean
   is (Id = 0
       or else (case Self.Code (Id).Op is
                  when Consume          =>
                    Disjoint_Bytes (Self.Classes, Arg, Self.Code (Id).Arg),
                  when At_End | Dead    => True,
                  when Accept_State     => Whole,
                  when At_Start | Split => False))
   with Inline, Pre => (Static => Id <= Self.Capacity);

   function Disjoint
     (Self : Program; Id : State_Id; Arg : Operand; Whole : Boolean)
      return Boolean
   is (if Id /= 0 and then Self.Code (Id).Op = Split
       then
         Excluded (Self, Self.Code (Id).Next_1.Id, Arg, Whole)
         and then Excluded (Self, Next_2 (Self.Code (Id)), Arg, Whole)
       else Excluded (Self, Id, Arg, Whole))
   with
     Inline,
     Pre => (Static => Links_Valid (Self) and then Id <= Self.Count);

   function Class_End
     (Classes : Class_Array; Arg : Operand; Text : String; First : Natural)
      return Natural
   with
     Pre  => (Static => First < Text'Length),
     Post =>
       (Static =>
          Class_End'Result in First .. Text'Length
          and then (for all I in First .. Class_End'Result - 1 =>
                      Matches_Byte (Classes, Arg, Text (Text'First + I))))
   is
   begin
      if Arg in 256 .. 511 then
         return Find_One (Text, First, Text'Length, Lower (Arg));
      end if;
      for I in Text'First + First .. Text'Last loop
         if not Matches_Byte (Classes, Arg, Text (I)) then
            return I - Text'First;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Text'First + First .. I =>
                   Matches_Byte (Classes, Arg, Text (J))));
      end loop;
      return Text'Length;
   end Class_End;

   --  Stop before the first possible exit from a wildcard loop.
   function Next_Byte
     (Classes : Class_Array; Key : Operand; Text : String; First : Natural)
      return Natural
   with
     Global => null,
     No_Inline,
     Pre    => (Static => First < Text'Length),
     Post   =>
       (Static =>
          Next_Byte'Result in First .. Text'Length
          and then (for all I in First .. Next_Byte'Result - 1 =>
                      not Matches_Byte (Classes, Key, Text (Text'First + I))));

   --  A wildcard may also stop at either arm of a literal choice.
   function Next_Either
     (Text : String; First : Natural; A, B : Character) return Natural
   with
     Global => null,
     No_Inline,
     Pre    => (Static => First < Text'Length),
     Post   =>
       (Static =>
          Next_Either'Result in First .. Text'Length
          and then (for all I in First .. Next_Either'Result - 1 =>
                      Text (Text'First + I) /= A
                      and then Text (Text'First + I) /= B));

   --  Skip only bytes that force the loop. A wildcard consumes
   --  everything until its continuation can start. Other classes
   --  can skip a whole run if every exit excludes the class.
   function Forced_End
     (Self  : Program;
      Atom  : Live_State;
      Other : State_Id;
      Text  : String;
      First : Natural;
      Whole : Boolean) return Natural
   with
     Inline,
     Pre  =>
       (Static =>
          Links_Valid (Self)
          and then Atom <= Self.Count
          and then Other <= Self.Count
          and then First < Text'Length),
     Post =>
       (Static =>
          Forced_End'Result in First .. Text'Length
          and then (for all I in First .. Forced_End'Result - 1 =>
                      Matches_Byte
                        (Self.Classes,
                         Self.Code (Atom).Arg,
                         Text (Text'First + I))
                      and then not Can_Enter (Self, Other, Text, I, Whole)))
   is
      Arg   : constant Operand := Self.Code (Atom).Arg;
      After : Natural;

      function No_Exit (Stop : Natural) return Boolean
      is (for all I in First .. Stop - 1 =>
            not Can_Enter (Self, Other, Text, I, Whole))
      with
        Ghost => Static,
        Pre   =>
          Links_Valid (Self)
          and then Other <= Self.Count
          and then Stop <= Text'Length;
   begin
      if Arg <= 255 then
         if Text (Text'First + First) /= Literal (Arg)
           or else Can_Enter (Self, Other, Text, First, Whole)
         then
            return First;
         end if;
         After := Run_End (Text, First, Text'Length, Literal (Arg));
         pragma Assert (Static => No_Exit (After));
      elsif Wildcard (Arg)
        and then Other /= 0
        and then Self.Code (Other).Op = Consume
      then
         After := Next_Byte (Self.Classes, Self.Code (Other).Arg, Text, First);
         pragma Assert (Static => No_Exit (After));
      elsif Wildcard (Arg)
        and then Other /= 0
        and then Self.Code (Other).Op = Split
        and then Starts_Literal (Self, Self.Code (Other).Next_1.Id)
        and then Starts_Literal (Self, Next_2 (Self.Code (Other)))
      then
         After :=
           Next_Either
             (Text,
              First,
              Literal (Self.Code (Self.Code (Other).Next_1.Id).Arg),
              Literal (Self.Code (Next_2 (Self.Code (Other))).Arg));
         pragma Assert (Static => No_Exit (After));
      elsif Disjoint (Self, Other, Arg, Whole) then
         After := Class_End (Self.Classes, Arg, Text, First);
         pragma
           Assert
             (Static =>
                (for all I in First .. After - 1 =>
                   Matches_Byte (Self.Classes, Arg, Text (Text'First + I))));
         pragma Assert (Static => No_Exit (After));
      else
         return First;
      end if;
      return After;
   end Forced_End;

   procedure Lemma_Run
     (Self            : Program;
      PC, Atom        : Live_State;
      Text            : String;
      First, After    : Natural;
      Whole, Required : Boolean;
      Last            : Natural;
      Stop            : Live_State;
      Fuel            : in out Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then PC <= Self.Count
       and then Atom <= Self.Count
       and then Self.Code (PC).Op = Split
       and then Self.Code (PC).Next_1.Id = Atom
       and then Self.Code (Atom).Op = Consume
       and then Self.Code (Atom).Next_1.Id = PC
       and then First < After
       and then After <= Text'Length
       and then (for all I in First .. After - 1 =>
                   Matches_Byte
                     (Self.Classes,
                      Self.Code (Atom).Arg,
                      Text (Text'First + I))
                   and then not Can_Enter
                                  (Self,
                                   Next_2 (Self.Code (PC)),
                                   Text,
                                   I,
                                   Whole))
       and then Model_States (Self, Text, Whole, First) (PC)
       and then (if Required
                 then
                   Stop <= Self.Count
                   and then Self.Code (Stop).Op = Accept_State
                   and then First <= Last
                   and then Last <= Text'Length
                   and then (if Whole then Last = Text'Length)
                   and then Fragment_Path
                              (Image (Self.Code, Self.Classes),
                               PC,
                               Stop,
                               Text,
                               First,
                               Last,
                               Fuel)),
     Post  =>
       Model_States (Self, Text, Whole, After) (PC)
       and then Fuel <= Fuel'Old
       and then (if Required
                 then
                   After <= Last
                   and then Fragment_Path
                              (Image (Self.Code, Self.Classes),
                               PC,
                               Stop,
                               Text,
                               After,
                               Last,
                               Fuel))
   is
      Alternative : constant State_Id := Next_2 (Self.Code (PC));
   begin
      for I in First .. After - 1 loop
         pragma Loop_Invariant (Fuel <= Fuel'Loop_Entry);
         pragma Loop_Invariant (Model_States (Self, Text, Whole, I) (PC));
         pragma
           Loop_Invariant
             (if Required
                then
                  I <= Last
                  and then Fragment_Path
                             (Image (Self.Code, Self.Classes),
                              PC,
                              Stop,
                              Text,
                              I,
                              Last,
                              Fuel));
         pragma Assert (not Can_Enter (Self, Alternative, Text, I, Whole));
         if Required then
            Lemma_Can_Enter
              (Self, Alternative, Text, I, Whole, True, Last, Stop, Fuel);
            pragma
              Assert
                (Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Atom,
                    Stop,
                    Text,
                    I,
                    Last,
                    Fuel - 1));
            Fuel := Fuel - 2;
         end if;
         Lemma_Model_Edge (Self, Text, Whole, I, PC, Atom);
         Lemma_Model_Consume (Self, Text, Whole, I, Atom, PC);
      end loop;
   end Lemma_Run;

   --  A decreasing chain of unambiguous instructions cannot exhaust
   --  the direct scan's budget. It ends at acceptance or at an anchored
   --  block whose start and end positions are fixed.
   function Terminal (Self : Program) return Live_State
   is (if Self.Block.Head /= 0
         and then Self.Block.Bottom = 2
         and then Self.Start in Self.Code'Range
         and then Self.Code (Self.Start).Op = At_Start
       then Self.Block.Head
       else 1);

   --  Search can scan for either first byte even when the two
   --  alternatives overlap. Only a disjoint pair can guarantee
   --  that the probe will never need a simulation workspace.
   function Byte_Choice (Self : Program; I : Live_State) return Boolean
   is (Self.Code (I).Op = Split
       and then Self.Code (I).Next_1.Id in 1 .. I - 1
       and then Next_2 (Self.Code (I)) in 1 .. I - 1
       and then Self.Code (Self.Code (I).Next_1.Id).Op = Consume
       and then Self.Code (Next_2 (Self.Code (I))).Op = Consume)
   with Inline, Pre => (Static => I <= Self.Capacity);

   --  A split between disjoint byte sets is unambiguous for
   --  every input. Both successors must also descend towards the
   --  terminal, so taking either one stays within the step budget.
   function Simple_Split (Self : Program; I : Live_State) return Boolean
   is (Byte_Choice (Self, I)
       and then Self.Code (I).Next_1.Id >= Terminal (Self)
       and then Next_2 (Self.Code (I)) >= Terminal (Self)
       and then Disjoint_Bytes
                  (Self.Classes,
                   Self.Code (Self.Code (I).Next_1.Id).Arg,
                   Self.Code (Next_2 (Self.Code (I))).Arg))
   with Inline, Pre => (Static => I <= Self.Capacity);

   function Direct_Only (Self : Program) return Boolean
   is (not Self.Valid
       or else (Self.Count <= Self.Capacity
                and then Self.Start in Terminal (Self) .. Self.Count
                and then (if Terminal (Self) = 1
                          then
                            Self.Code (1).Op = Accept_State
                            and then Self.Code (Self.Start).Op /= Dead
                          else
                            Self.Block.Bottom = 2
                            and then Self.Code (Self.Start).Op = At_Start
                            and then Self.Code (Terminal (Self)).Op = Split)
                and then (for all I in 1 .. Self.Start =>
                            (if I > Terminal (Self)
                             then
                               (Self.Code (I).Op in At_Start | At_End | Consume
                                and then Self.Code (I).Next_1.Id
                                         in Terminal (Self) .. I - 1)
                               or else Simple_Split (Self, I)
                               --  A whole match enters a fixed-end block.
                               --  A search starts below it at the exit.
                               or else (I = Self.Start
                                        and then I = Self.Block.Head
                                        and then Self.Code (I).Op = Split
                                        and then Self.Restart.Id in 1 .. I - 1
                                        and then Self.Code (Self.Restart.Id).Op
                                                 = Consume)))))
   with No_Inline;

   function Workspace_Size (Self : Program) return Workspace_Capacity
   is (if Direct_Only (Self) then 0 else Self.Count);

   --  A possible consume must also have a viable successor.
   function Can_Follow
     (Self   : Program;
      Id     : State_Id;
      Text   : String;
      Offset : Natural;
      Whole  : Boolean) return Boolean
   is (Id /= 0
       and then (Self.Code (Id).Op /= Consume
                 or else (Offset < Text'Length
                          and then Can_Enter
                                     (Self,
                                      Self.Code (Id).Next_1.Id,
                                      Text,
                                      Offset + 1,
                                      Whole))))
   with
     No_Inline,
     Pre =>
       (Static =>
          Links_Valid (Self)
          and then Id <= Self.Count
          and then Offset <= Text'Length);

   procedure Lemma_Can_Follow
     (Self            : Program;
      Id              : State_Id;
      Text            : String;
      Offset          : Natural;
      Whole, Required : Boolean;
      Last            : Natural;
      Stop            : Live_State;
      Fuel            : Path_Steps)
   with
     Ghost => Static,
     Pre   =>
       Links_Valid (Self)
       and then Id <= Self.Count
       and then Stop <= Self.Capacity
       and then Offset <= Text'Length
       and then (if Required
                 then
                   Self.Code (Stop).Op = Accept_State
                   and then Offset <= Last
                   and then Last <= Text'Length
                   and then Fuel > 0
                   and then (if Whole then Last = Text'Length)),
     Post  =>
       (if Required
          and then Fragment_Path
                     (Image (Self.Code, Self.Classes),
                      Id,
                      Stop,
                      Text,
                      Offset,
                      Last,
                      Fuel - 1)
        then Can_Follow (Self, Id, Text, Offset, Whole))
   is
   begin
      if Required
        and then Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Id,
                    Stop,
                    Text,
                    Offset,
                    Last,
                    Fuel - 1)
      then
         pragma Assert (Id /= 0);
         if Self.Code (Id).Op = Consume then
            declare
               Next : constant State_Id := Self.Code (Id).Next_1.Id;
            begin
               pragma Assert (Offset < Last and then Fuel >= 2);
               pragma
                 Assert
                   (Fragment_Path
                      (Image (Self.Code, Self.Classes),
                       Next,
                       Stop,
                       Text,
                       Offset + 1,
                       Last,
                       Fuel - 2));
               Lemma_Can_Enter
                 (Self,
                  Next,
                  Text,
                  Offset + 1,
                  Whole,
                  True,
                  Last,
                  Stop,
                  Fuel - 1);
            end;
         end if;
      end if;
   end Lemma_Can_Follow;

   --  Alternatives are left associated. On an ambiguous split, look
   --  through a bounded number of preceding alternatives. A candidate
   --  must admit the current byte and a possible successor. Stops on
   --  cyclic splits even without consuming any input.
   Choice_Depth : constant := 8;
   function Can_Choose
     (Self   : Program;
      Id     : State_Id;
      Text   : String;
      Offset : Natural;
      Whole  : Boolean;
      Depth  : Natural := Choice_Depth) return Boolean
   is (if Depth > 0 and then Id /= 0 and then Self.Code (Id).Op = Split
       then
         (declare
            Right : constant State_Id := Next_2 (Self.Code (Id));
          begin
            (First_Step (Self, Right, Text, Offset, Whole)
             and then Can_Follow (Self, Right, Text, Offset, Whole))
            or else Can_Choose
                      (Self,
                       Self.Code (Id).Next_1.Id,
                       Text,
                       Offset,
                       Whole,
                       Depth - 1))
       else
         (Depth = Choice_Depth
          or else First_Step (Self, Id, Text, Offset, Whole))
         and then Can_Follow (Self, Id, Text, Offset, Whole))
   with
     No_Inline,
     Pre                =>
       (Static =>
          Links_Valid (Self)
          and then Id <= Self.Count
          and then Offset <= Text'Length),
     Subprogram_Variant => (Decreases => Depth);

   procedure Lemma_Can_Choose
     (Self            : Program;
      Id              : State_Id;
      Text            : String;
      Offset          : Natural;
      Whole, Required : Boolean;
      Last            : Natural;
      Stop            : Live_State;
      Fuel            : Path_Steps;
      Depth           : Natural := Choice_Depth)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Depth),
     Pre                =>
       Links_Valid (Self)
       and then Id <= Self.Count
       and then Stop <= Self.Capacity
       and then Offset <= Text'Length
       and then (if Required
                 then
                   Self.Code (Stop).Op = Accept_State
                   and then Offset <= Last
                   and then Last <= Text'Length
                   and then Fuel > 0
                   and then (if Whole then Last = Text'Length)),
     Post               =>
       (if Required
          and then Fragment_Path
                     (Image (Self.Code, Self.Classes),
                      Id,
                      Stop,
                      Text,
                      Offset,
                      Last,
                      Fuel - 1)
        then Can_Choose (Self, Id, Text, Offset, Whole, Depth))
   is
   begin
      if Required
        and then Fragment_Path
                   (Image (Self.Code, Self.Classes),
                    Id,
                    Stop,
                    Text,
                    Offset,
                    Last,
                    Fuel - 1)
      then
         if Depth > 0 and then Id /= 0 and then Self.Code (Id).Op = Split then
            declare
               Right : constant State_Id := Next_2 (Self.Code (Id));
            begin
               pragma Assert (Fuel >= 2);
               Lemma_First_Step
                 (Self,
                  Right,
                  Text,
                  Offset,
                  Whole,
                  True,
                  Last,
                  Stop,
                  Fuel - 1);
               Lemma_Can_Follow
                 (Self,
                  Right,
                  Text,
                  Offset,
                  Whole,
                  True,
                  Last,
                  Stop,
                  Fuel - 1);
               Lemma_Can_Choose
                 (Self,
                  Self.Code (Id).Next_1.Id,
                  Text,
                  Offset,
                  Whole,
                  True,
                  Last,
                  Stop,
                  Fuel - 1,
                  Depth - 1);
            end;
         else
            Lemma_First_Step
              (Self, Id, Text, Offset, Whole, True, Last, Stop, Fuel);
            Lemma_Can_Follow
              (Self, Id, Text, Offset, Whole, True, Last, Stop, Fuel);
         end if;
      end if;
   end Lemma_Can_Choose;

   --  A small expression can exceed its state count in just a few
   --  iterations of a byte loop. Allow a longer probe at the first
   --  candidate and when the filter has skipped several positions.
   --  Limit overlapping probes to avoid rescanning long failed runs.
   Probe_Length : constant := 64;
   Probe_Gap    : constant := 4;

   --  Encode lexicographic progress in one integer. Either component
   --  can span the entire Natural range. Advancing Major outweighs
   --  any change to Minor, and the rank fits in Long_Long_Integer.
   function Rank (Major, Minor : Natural) return Long_Long_Integer
   is (Long_Long_Integer (Major)
       * (Long_Long_Integer (Natural'Last) + 1)
       + Long_Long_Integer (Minor))
   with Inline;

   --  One transition to Target has already used one unit of fuel.
   --  Keep the arithmetic in ghost code. GNAT FSF 16 otherwise emits
   --  finalizers for the big integer temporaries in static assertions.
   function Path_After_Step
     (Code   : Code_Array;
      Target : State_Id;
      Text   : String;
      Offset : Natural;
      W      : Path_Witness;
      Fuel   : Path_Steps) return Boolean
   is (Fuel > 0
       and then Fragment_Path
                  (Code, Target, W.Stop, Text, Offset, W.Last, Fuel - 1))
   with Ghost => Static, Pre => Offset <= W.Last and W.Last <= Text'Length;

   --  Both the untouched split and the end of a forced run have
   --  a path from PC. Unfold that single step before choosing a side.
   procedure Lemma_Split
     (Self     : Program;
      PC       : Live_State;
      Text     : String;
      Offset   : Natural;
      W        : Path_Witness;
      Fuel     : Path_Steps;
      Required : Boolean)
   with
     Ghost => Static,
     Pre   =>
       PC in Self.Code'Range
       and then Self.Code (PC).Op = Split
       and then (if Required
                 then
                   PC /= W.Stop
                   and then Offset <= W.Last
                   and then W.Last <= Text'Length
                   and then Fragment_Path
                              (Image (Self.Code, Self.Classes),
                               PC,
                               W.Stop,
                               Text,
                               Offset,
                               W.Last,
                               Fuel)),
     Post  =>
       (if Required
        then
          Path_After_Step
            (Image (Self.Code, Self.Classes),
             Self.Code (PC).Next_1.Id,
             Text,
             Offset,
             W,
             Fuel)
          or else Path_After_Step
                    (Image (Self.Code, Self.Classes),
                     Next_2 (Self.Code (PC)),
                     Text,
                     Offset,
                     W,
                     Fuel))
   is
   begin
      pragma Assert (Image (Self.Code, Self.Classes) (PC).Op = Split);
   end Lemma_Split;

   --  Reject excludes this start only. The chosen witness thus survives
   --  every rejection until we reach its start, if the input matches.
   function Try_At
     (Self   : Program;
      Text   : String;
      Whole  : Boolean;
      Start  : Natural;
      Extend : Boolean := False) return Decision
   with
     Global => null,
     Pre    =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Start <= Text'Length
          and then (not Whole or Start = 0)),
     Post   =>
       (Static =>
          (case Try_At'Result is
             when Accept_Input => NFA_Accepts (Self, Text, Whole),
             when Reject       =>
               not NFA_Accepts (Self, Text, Whole)
               or else Witness (Self, Text, Whole).First /= Start,
             when Simulate     => not Direct_Only (Self)))
   is
      PC         : State_Id := Entry_For (Self, Whole);
      Offset     : Natural := Start;
      Remaining  : Natural :=
        (if Extend
         then Natural'Max (Probe_Length, Self.Count)
         else Self.Count);
      Target     : State_Id;
      Anchored   : constant Boolean :=
        Whole or else Self.Code (Self.Start).Op = At_Start;
      W          : constant Path_Witness := Witness (Self, Text, Whole)
      with Ghost => Static;
      On_Failure : Decision range Reject .. Simulate := Reject;
      Required   : Boolean :=
        NFA_Accepts (Self, Text, Whole) and then Start = W.First
      with Ghost => Static;
      Fuel       : Path_Steps := W.Fuel
      with Ghost => Static;
   begin
      Lemma_Model_Entry (Self, Text, Whole, Offset);
      if PC /= Self.Start then
         Lemma_Model_Edge (Self, Text, Whole, Offset, Self.Start, PC);
      end if;
      loop
         pragma Loop_Invariant (Offset <= Text'Length);
         pragma Loop_Invariant (PC in 1 .. Self.Count);
         pragma Loop_Invariant (Static => Fuel <= W.Fuel);
         pragma
           Loop_Invariant
             (Remaining <= Natural'Max (Probe_Length, Self.Count));
         pragma
           Loop_Invariant
             (Static =>
                (if Direct_Only (Self)
                 then
                   PC in Terminal (Self) .. Entry_For (Self, Whole)
                   and then Remaining >= PC
                   and then On_Failure = Reject));
         pragma
           Loop_Invariant
             (Static =>
                Required
                = (On_Failure = Reject
                   and then NFA_Accepts (Self, Text, Whole)
                   and then Start = W.First));
         pragma
           Loop_Variant (Decreases => Rank (Text'Length - Offset, Remaining));
         pragma
           Loop_Invariant
             (Static => Model_States (Self, Text, Whole, Offset) (PC));
         pragma
           Loop_Invariant
             (Static =>
                (if Required
                 then
                   Offset <= W.Last
                   and then Fragment_Path
                              (Image (Self.Code, Self.Classes),
                               PC,
                               W.Stop,
                               Text,
                               Offset,
                               W.Last,
                               Fuel)));

         if Remaining = 0 then
            return Simulate;
         end if;
         Target := Self.Code (PC).Next_1.Id;
         case Self.Code (PC).Op is
            when Consume      =>
               if Offset = Text'Length
                 or else not Matches_Byte
                               (Self.Classes,
                                Self.Code (PC).Arg,
                                Text (Text'First + Offset))
               then
                  pragma Assert (Static => not Required);
                  return On_Failure;
               end if;

            when At_Start     =>
               if Offset /= 0 then
                  pragma Assert (Static => not Required);
                  return On_Failure;
               end if;

            when At_End       =>
               if Offset /= Text'Length then
                  pragma Assert (Static => not Required);
                  return On_Failure;
               end if;

            when Accept_State =>
               if not Whole or else Offset = Text'Length then
                  pragma
                    Assert
                      (Static =>
                         Accepting
                           (Self, Model_States (Self, Text, Whole, Offset)));
                  return Accept_Input;
               else
                  pragma Assert (Static => not Required);
                  return On_Failure;
               end if;

            when Split        =>
               pragma
                 Assert
                   (Static =>
                      (if Direct_Only (Self)
                       then
                         (PC = Self.Block.Head
                          and then Anchored
                          and then (Whole or else Self.Block.Bottom = 2))
                         or else Simple_Split (Self, PC)));
               if PC = Self.Block.Head
                 and then Anchored
                 and then (Whole or else Self.Block.Bottom = 2)
               then
                  Lemma_Block_Result
                    (Self,
                     Self.Block,
                     Text,
                     Whole,
                     Offset,
                     Required,
                     W.Stop,
                     W.Last,
                     Fuel);
                  if Match_Block (Self, Self.Block, Text, Offset) then
                     return Accept_Input;
                  end if;
                  pragma Assert (Static => not Required);
                  return On_Failure;
               end if;
               pragma
                 Assert
                   (Static =>
                      (if Direct_Only (Self)
                       then
                         Simple_Split (Self, PC)
                         and then not (Can_Enter
                                         (Self, Target, Text, Offset, Whole)
                                       and then Can_Enter
                                                  (Self,
                                                   Next_2 (Self.Code (PC)),
                                                   Text,
                                                   Offset,
                                                   Whole))));
               --  With a fixed start, a forced run can span the entire
               --  text. When retrying later starts, keep each probe
               --  bounded even if the same suffix is examined again.
               if (Anchored or else Text'Length - Offset <= Probe_Length)
                 and then On_Failure = Reject
                 and then Target /= 0
                 and then Self.Code (Target).Op = Consume
                 and then Self.Code (Target).Next_1.Id = PC
                 and then Offset < Text'Length
               then
                  declare
                     Stop : constant Natural :=
                       Forced_End
                         (Self,
                          Target,
                          Next_2 (Self.Code (PC)),
                          Text,
                          Offset,
                          Whole);
                  begin
                     if Stop > Offset then
                        Lemma_Run
                          (Self,
                           PC,
                           Target,
                           Text,
                           Offset,
                           Stop,
                           Whole,
                           Required,
                           W.Last,
                           W.Stop,
                           Fuel);
                        Offset := Stop;
                        Remaining := Self.Count;
                     end if;
                  end;
               end if;
               Lemma_Split (Self, PC, Text, Offset, W, Fuel, Required);
               if not Anchored
                 and then Offset > Start
                 and then Target = Self.Restart.Id
               then
                  --  The scan will consider the later start separately.
                  --  At this start it suffices to try the other branch.
                  Lemma_No_Return
                    (Image (Self.Code, Self.Classes),
                     Target,
                     Text,
                     W,
                     Offset,
                     Fuel,
                     Required);
                  Target := Next_2 (Self.Code (PC));
               --  A failed literal on the right can eliminate that
               --  alternative before inspecting a deep choice on the left.
               elsif Starts_Literal (Self, Next_2 (Self.Code (PC)))
                 and then (Offset = Text'Length
                           or else Text (Text'First + Offset)
                                   /= Literal
                                        (Self.Code (Next_2 (Self.Code (PC)))
                                           .Arg))
               then
                  pragma
                    Assert
                      (Static =>
                         not Can_Enter
                               (Self,
                                Next_2 (Self.Code (PC)),
                                Text,
                                Offset,
                                Whole));
                  Lemma_Can_Enter
                    (Self,
                     Next_2 (Self.Code (PC)),
                     Text,
                     Offset,
                     Whole,
                     Required,
                     W.Last,
                     W.Stop,
                     Fuel);
               elsif not Can_Enter (Self, Target, Text, Offset, Whole) then
                  Lemma_Can_Enter
                    (Self,
                     Target,
                     Text,
                     Offset,
                     Whole,
                     Required,
                     W.Last,
                     W.Stop,
                     Fuel);
                  Target := Next_2 (Self.Code (PC));
               elsif not Can_Enter
                           (Self, Next_2 (Self.Code (PC)), Text, Offset, Whole)
               then
                  Lemma_Can_Enter
                    (Self,
                     Next_2 (Self.Code (PC)),
                     Text,
                     Offset,
                     Whole,
                     Required,
                     W.Last,
                     W.Stop,
                     Fuel);
               elsif (not Whole or else Offset = Text'Length)
                 and then Next_2 (Self.Code (PC)) /= 0
                 and then Self.Code (Next_2 (Self.Code (PC))).Op = Accept_State
               then
                  Lemma_Model_Edge
                    (Self, Text, Whole, Offset, PC, Next_2 (Self.Code (PC)));
                  pragma
                    Assert
                      (Static =>
                         Accepting
                           (Self, Model_States (Self, Text, Whole, Offset)));
                  return Accept_Input;
               elsif not Can_Choose (Self, Target, Text, Offset, Whole) then
                  Lemma_Can_Choose
                    (Self,
                     Target,
                     Text,
                     Offset,
                     Whole,
                     Required,
                     W.Last,
                     W.Stop,
                     Fuel);
                  Target := Next_2 (Self.Code (PC));
               elsif not Can_Choose
                           (Self, Next_2 (Self.Code (PC)), Text, Offset, Whole)
               then
                  Lemma_Can_Choose
                    (Self,
                     Next_2 (Self.Code (PC)),
                     Text,
                     Offset,
                     Whole,
                     Required,
                     W.Last,
                     W.Stop,
                     Fuel);
               else
                  --  One path can prove success even if several are viable.
                  --  Try a viable exit from a byte loop before continuing
                  --  the loop. Only the full simulator can then reject.
                  if Target /= 0
                    and then Self.Code (Target).Op = Consume
                    and then Self.Code (Target).Next_1.Id = PC
                  then
                     Target := Next_2 (Self.Code (PC));
                  end if;
                  --  Stop extending the probe at the first guess.
                  Remaining := Natural'Min (Self.Count, Remaining);
                  On_Failure := Simulate;
                  Required := False;
               end if;

            when Dead         =>
               pragma Assert (Static => not Required);
               return On_Failure;
         end case;
         pragma
           Assert
             (Static =>
                (if Required
                 then
                   (if Self.Code (PC).Op = Consume then Offset < W.Last)
                   and then Path_After_Step
                              (Image (Self.Code, Self.Classes),
                               Target,
                               Text,
                               (if Self.Code (PC).Op = Consume
                                then Offset + 1
                                else Offset),
                               W,
                               Fuel)));
         if Target = 0 then
            pragma Assert (Static => not Required);
            return On_Failure;
         end if;
         if Self.Code (PC).Op = Consume then
            Lemma_Model_Consume (Self, Text, Whole, Offset, PC, Target);
            Offset := Offset + 1;
            --  A speculative path can only establish success. Limit the
            --  trial to one program length even at an anchored start,
            --  so a late failure does not force a second full scan.
            Remaining :=
              (if Anchored and then On_Failure = Reject
               then Self.Count
               else Remaining - 1);
         else
            Lemma_Model_Edge (Self, Text, Whole, Offset, PC, Target);
            Remaining := Remaining - 1;
         end if;
         Fuel := (if Fuel > 0 then Fuel - 1 else 0);
         PC := Target;
      end loop;
   end Try_At;

   --  A single-byte scan tests two intervals (Left .. Left_High
   --  and Right .. Right_High). A consecutive scan instead tests
   --  the two literal pairs (Left, Right) and (Left_High, Right_High).
   type Initials is record
      Left, Right, Left_High, Right_High : Character;
   end record;
   function Pair_Of (A, B : Operand) return Initials
   is ((Lower (A),
        Lower (B),
        (if A <= 255 then Lower (A) else Upper (A)),
        (if B <= 255 then Lower (B) else Upper (B))))
   with Inline;
   function Hit (C : Character; Pair : Initials) return Boolean
   is (C in Pair.Left .. Pair.Left_High or C in Pair.Right .. Pair.Right_High)
   with Inline;

   procedure Lemma_Pair (Classes : Class_Array; A, B : Operand)
   with
     Ghost => Static,
     Post  =>
       (if A not in 256 .. Last_Mask and then B not in 256 .. Last_Mask
        then
          (for all C in Character =>
             Hit (C, Pair_Of (A, B))
             = (Matches_Byte (Classes, A, C) or Matches_Byte (Classes, B, C))))
   is
   begin
      pragma Assert (if A <= 255 then Lower (A) = Literal (A));
      pragma Assert (if B <= 255 then Lower (B) = Literal (B));
   end Lemma_Pair;

   --  Either alternative may begin a match. For consecutive literals,
   --  require both bytes at their exact offsets.
   function Candidate
     (Text : String; I : Natural; Pair : Initials; Consecutive : Boolean)
      return Boolean
   is (I < Text'Length - Boolean'Pos (Consecutive)
       and then (if Consecutive
                 then
                   (Text (Text'First + I) = Pair.Left
                    and Text (Text'First + (I + 1)) = Pair.Right)
                   or (Text (Text'First + I) = Pair.Left_High
                       and Text (Text'First + (I + 1)) = Pair.Right_High)
                 else Hit (Text (Text'First + I), Pair)))
   with Inline;

   --  Use fixed-size, branch-free tests so the compiler can check a
   --  chunk at once. Only a potential hit needs a byte-by-byte scan.
   subtype Chunk is String (1 .. 16);
   function Has_Byte
     (Text : String; Start : Natural; Pair : Initials; Consecutive : Boolean)
      return Boolean
   with
     Inline,
     Global => null,
     Pre    =>
       (Static =>
          Start <= (Text'Length - Boolean'Pos (Consecutive)) - Chunk'Length),
     Post   =>
       (Static =>
          Has_Byte'Result
          = (for some I in Start .. Start + (Chunk'Length - 1) =>
               Candidate (Text, I, Pair, Consecutive)))
   is
      First : constant Positive := Text'First + Start;
      Last  : constant Positive := First + (Chunk'Length - 1);
      Left  : constant Chunk := Text (First .. Last);
      type Lanes is array (Chunk'Range) of Boolean;
      Empty : constant Lanes := [others => False];
      Hits  : Lanes;
   begin
      if Consecutive then
         declare
            Right : constant Chunk := Text (First + 1 .. Last + 1);
         begin
            Hits :=
              [for I in Chunk'Range =>
                 (Left (I) = Pair.Left and Right (I) = Pair.Right)
                 or (Left (I) = Pair.Left_High
                     and Right (I) = Pair.Right_High)];
         end;
      elsif Pair.Left = Pair.Left_High and then Pair.Right = Pair.Right_High
      then
         Hits :=
           [for I in Chunk'Range =>
              Left (I) = Pair.Left or Left (I) = Pair.Right];
      else
         Hits := [for I in Chunk'Range => Hit (Left (I), Pair)];
      end if;
      pragma
        Assert
          (Static =>
             (Hits = Empty) = (for all I in Chunk'Range => not Hits (I)));
      pragma
        Assert
          (Static =>
             (for all I in Start .. Start + (Chunk'Length - 1) =>
                Candidate (Text, I, Pair, Consecutive)
                = Hits ((I - Start) + 1)));
      pragma
        Assert
          (Static =>
             (for all J in Chunk'Range =>
                Hits (J)
                = Candidate (Text, Start + (J - 1), Pair, Consecutive)));
      return Hits /= Empty;
   end Has_Byte;

   function Find_Byte
     (Text        : String;
      Start       : Natural;
      Pair        : Initials;
      Consecutive : Boolean := False) return Natural
   with
     Global => null,
     Inline,
     Pre    => (Static => Start <= Text'Length),
     Post   =>
       (Static =>
          Find_Byte'Result in Start .. Text'Length
          and then (for all K in Start .. Find_Byte'Result - 1 =>
                      not Candidate (Text, K, Pair, Consecutive)))
   is
      K     : Natural := Start;
      Limit : constant Integer := Text'Length - Boolean'Pos (Consecutive);
   begin
      while K <= Limit - Chunk'Length loop
         pragma Loop_Invariant (K in Start .. Text'Length);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Start .. K - 1 =>
                   not Candidate (Text, J, Pair, Consecutive)));
         pragma Loop_Variant (Increases => K);
         exit when Has_Byte (Text, K, Pair, Consecutive);
         pragma
           Assert
             (Static =>
                (for all J in K .. K + (Chunk'Length - 1) =>
                   not Candidate (Text, J, Pair, Consecutive)));
         K := K + Chunk'Length;
      end loop;
      --  An overlapping final chunk can reject a short tail at once.
      if K < Limit
        and then K > Limit - Chunk'Length
        and then Limit >= Chunk'Length
        and then not Has_Byte (Text, Limit - Chunk'Length, Pair, Consecutive)
      then
         return Text'Length;
      end if;
      for I in K .. Limit - 1 loop
         if Candidate (Text, I, Pair, Consecutive) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Start .. I =>
                   not Candidate (Text, J, Pair, Consecutive)));
      end loop;
      return Text'Length;
   end Find_Byte;

   function Next_Byte
     (Classes : Class_Array; Key : Operand; Text : String; First : Natural)
      return Natural
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Members);
      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Hit);
   begin
      if Key <= 255 then
         return Find_One (Text, First, Text'Length, Literal (Key));
      elsif Key not in 256 .. Last_Mask then
         Lemma_Pair (Classes, Key, Key);
         return Find_Byte (Text, First, Pair_Of (Key, Key));
      else
         return Find_Class (Text, First, Members (Classes, Key));
      end if;
   end Next_Byte;

   function Next_Either
     (Text : String; First : Natural; A, B : Character) return Natural
   is (Find_Byte (Text, First, (A, B, A, B)));

   procedure Lemma_Final (Self : Program; Text : String; Whole : Boolean)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Self.Final.Id /= 0
       and then (Whole or else Self.Final.Id = 3),
     Post  =>
       (if NFA_Accepts (Self, Text, Whole)
        then
          Text'Length > 0
          and then Matches_Byte
                     (Self.Classes,
                      Self.Code (Self.Final.Id).Arg,
                      Text (Text'Last)))
   is
      K      : constant Live_State := Self.Final.Id;
      W      : constant Path_Witness :=
        Witness (Self, Text, Whole, Original => True);
      Cut    : Natural;
      Prefix : Big_Integer;
   begin
      if NFA_Accepts (Self, Text, Whole) then
         pragma Assert (W.Stop = 1);
         pragma Assert (Fragment_Closed (Self, K, K));
         Lemma_Path_Decompose
           (Image (Self.Code, Self.Classes),
            Self.Count,
            K,
            Self.Start,
            K,
            W.Stop,
            Text,
            W.First,
            W.Last,
            W.Fuel,
            Cut,
            Prefix);
         pragma Assert (Cut = Text'Length - 1);
      end if;
   end Lemma_Final;

   --  If the second consume is a literal, scanning for it skips
   --  failed starts even when the first byte is very common.
   function Second_Literal (Self : Program) return State_Id
   is (if Self.Code (Self.Restart.Id).Op = Consume
         and then Starts_Literal (Self, Self.Code (Self.Restart.Id).Next_1.Id)
       then Self.Code (Self.Restart.Id).Next_1.Id
       else 0)
   with Inline, Pre => (Static => Internal_Valid (Self) and then Self.Valid);

   procedure Lemma_Second (Self : Program; Text : String)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Second_Literal (Self) /= 0,
     Post  =>
       (if NFA_Accepts (Self, Text, False)
        then
          Witness (Self, Text, False).First < Text'Length - 1
          and then Hit
                     (Text
                        (Text'First + (Witness (Self, Text, False).First + 1)),
                      (others =>
                         Literal (Self.Code (Second_Literal (Self)).Arg))))
   is
      W      : constant Path_Witness := Witness (Self, Text, False);
      Second : constant Live_State := Second_Literal (Self);
   begin
      if NFA_Accepts (Self, Text, False) then
         pragma Assert (W.Fuel > 0 and then W.First < W.Last);
         pragma
           Assert
             (Fragment_Path
                (Image (Self.Code, Self.Classes),
                 Second,
                 W.Stop,
                 Text,
                 W.First + 1,
                 W.Last,
                 W.Fuel - 1));
         Lemma_First_Step
           (Self,
            Second,
            Text,
            W.First + 1,
            False,
            True,
            W.Last,
            W.Stop,
            W.Fuel);
      end if;
   end Lemma_Second;

   --  Walk a bounded number of splits to collect possible first and
   --  second bytes. Keep two 64-bit sets. Collisions of the low six
   --  bits only admit extra candidates. If a branch can
   --  stop after one byte, allow every successor, including the end.
   type Byte_Slots is array (0 .. 63) of Boolean with Pack;
   function Slot (C : Character) return Natural
   is (Character'Pos (C) mod 64)
   with Inline;
   All_Slots   : constant Byte_Slots := [others => True];
   type Prefix_Filter is record
      First, Second : Byte_Slots := [others => False];
   end record;
   Any_Start   : constant Prefix_Filter := (others => All_Slots);
   Split_Depth : constant := 4;

   function Union (L, R : Prefix_Filter) return Prefix_Filter
   is (L.First or R.First, L.Second or R.Second)
   with
     Inline,
     Post =>
       (Static =>
          (if L = Any_Start or else R = Any_Start
           then Union'Result = Any_Start)
          and then (if L.Second = All_Slots or else R.Second = All_Slots
                    then Union'Result.Second = All_Slots));

   function One_Slot (C : Character) return Byte_Slots
   with Inline, Post => (Static => One_Slot'Result (Slot (C)))
   is
      Result : Byte_Slots := [others => False];
   begin
      Result (Slot (C)) := True;
      return Result;
   end One_Slot;

   --  Filter the pair together. Independent sets of first and second
   --  bytes would also admit every cross-combination of alternatives.
   --  Collisions merely send extra candidates to Try_At.
   function Joined (A, B : Character) return Character
   is (Character'Val ((5 * Character'Pos (A) + Character'Pos (B)) mod 64))
   with Inline;

   function Filter_For
     (Self : Program; Id : State_Id; Depth : Natural) return Prefix_Filter
   is (if Starts_Literal (Self, Id)
       then
         (declare
            Next : constant State_Id := Self.Code (Id).Next_1.Id;
          begin
            (First  => One_Slot (Literal (Self.Code (Id).Arg)),
             Second =>
               (if Starts_Literal (Self, Next)
                then
                  One_Slot
                    (Joined
                       (Literal (Self.Code (Id).Arg),
                        Literal (Self.Code (Next).Arg)))
                else All_Slots)))
       elsif Id /= 0 and then Self.Code (Id).Op = Split and then Depth > 0
       then
         Union
           (Filter_For (Self, Self.Code (Id).Next_1.Id, Depth - 1),
            Filter_For (Self, Next_2 (Self.Code (Id)), Depth - 1))
       else Any_Start)
   with
     Pre                =>
       (Static => Links_Valid (Self) and then Id <= Self.Count),
     Subprogram_Variant => (Decreases => Depth);

   function Possible
     (G : Prefix_Filter; Text : String; I : Natural) return Boolean
   is (G.First (Slot (Text (Text'First + I)))
       and then (G.Second = All_Slots
                 or else (I < Text'Length - 1
                          and then G.Second
                                     (Slot
                                        (Joined
                                           (Text (Text'First + I),
                                            Text ((Text'First + I) + 1)))))))
   with Ghost => Static, Pre => I < Text'Length;

   --  Select the one-byte or two-byte scan once per call. The latter
   --  stops one byte early so both reads stay within the input even
   --  when its last index is Positive'Last.
   function Find_Possible
     (Text : String; Start : Natural; G : Prefix_Filter) return Natural
   with
     No_Inline,
     Global => null,
     Pre    => (Static => Start < Text'Length),
     Post   =>
       (Static =>
          Find_Possible'Result in Start .. Text'Length
          and then (for all K in Start .. Find_Possible'Result - 1 =>
                      not Possible (G, Text, K)))
   is
   begin
      if G.Second = All_Slots then
         for J in Text'First + Start .. Text'Last loop
            if G.First (Slot (Text (J))) then
               return J - Text'First;
            end if;
            pragma
              Loop_Invariant
                (Static =>
                   (for all K in Start .. J - Text'First =>
                      not Possible (G, Text, K)));
         end loop;
      else
         for J in Text'First + Start .. Text'Last - 1 loop
            if G.First (Slot (Text (J)))
              and then G.Second (Slot (Joined (Text (J), Text (J + 1))))
            then
               return J - Text'First;
            end if;
            pragma
              Loop_Invariant
                (Static =>
                   (for all K in Start .. J - Text'First =>
                      not Possible (G, Text, K)));
         end loop;
      end if;
      return Text'Length;
   end Find_Possible;

   --  Any accepting path through these splits must survive both tests.
   procedure Lemma_Filter
     (Self     : Program;
      Id       : State_Id;
      Depth    : Natural;
      Text     : String;
      W        : Path_Witness;
      Fuel     : Path_Steps;
      Required : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Internal_Valid (Self)
       and then Id <= Self.Count
       and then W.Stop <= Self.Count
       and then W.First <= W.Last
       and then W.Last <= Text'Length
       and then (if Required
                 then
                   Self.Code (W.Stop).Op = Accept_State
                   and then Fragment_Path
                              (Image (Self.Code, Self.Classes),
                               Id,
                               W.Stop,
                               Text,
                               W.First,
                               W.Last,
                               Fuel)),
     Post               =>
       (if Required and then Filter_For (Self, Id, Depth) /= Any_Start
        then
          W.First < Text'Length
          and then Possible (Filter_For (Self, Id, Depth), Text, W.First)),
     Subprogram_Variant => (Decreases => Depth)
   is
      --  Any deterministic pair function works, including one with
      --  collisions. Every matching pair sets the slot we probe.
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Joined);
      G : constant Prefix_Filter := Filter_For (Self, Id, Depth);
   begin
      if not Required or else G = Any_Start then
         return;
      end if;
      pragma Assert (Id /= 0 and then Id /= W.Stop and then Fuel > 0);
      if Starts_Literal (Self, Id) then
         declare
            Next : constant State_Id := Self.Code (Id).Next_1.Id;
         begin
            pragma Assert (W.First < W.Last);
            pragma
              Assert
                (Text (Text'First + W.First) = Literal (Self.Code (Id).Arg));
            if Starts_Literal (Self, Next) then
               pragma
                 Assert
                   (Fragment_Path
                      (Image (Self.Code, Self.Classes),
                       Next,
                       W.Stop,
                       Text,
                       W.First + 1,
                       W.Last,
                       Fuel - 1));
               Lemma_First_Step
                 (Self,
                  Next,
                  Text,
                  W.First + 1,
                  False,
                  True,
                  W.Last,
                  W.Stop,
                  Fuel);
            end if;
         end;
      else
         pragma Assert (Self.Code (Id).Op = Split and then Depth > 0);
         declare
            A : constant State_Id := Self.Code (Id).Next_1.Id;
            B : constant State_Id := Next_2 (Self.Code (Id));
            L : constant Prefix_Filter := Filter_For (Self, A, Depth - 1);
            R : constant Prefix_Filter := Filter_For (Self, B, Depth - 1);
         begin
            pragma Assert (G = Union (L, R));
            pragma Assert (L /= Any_Start and then R /= Any_Start);
            if Fragment_Path
                 (Image (Self.Code, Self.Classes),
                  A,
                  W.Stop,
                  Text,
                  W.First,
                  W.Last,
                  Fuel - 1)
            then
               Lemma_Filter (Self, A, Depth - 1, Text, W, Fuel - 1, True);
            else
               Lemma_Filter (Self, B, Depth - 1, Text, W, Fuel - 1, True);
            end if;
            pragma
              Assert
                (Possible (L, Text, W.First)
                   or else Possible (R, Text, W.First));
         end;
      end if;
   end Lemma_Filter;

   --  Test a short literal prefix. A fixed limit bounds both the
   --  lookahead and stack depth even if the next link forms a cycle.
   subtype Lookahead is Natural range 0 .. 7;
   function Literal_Prefix
     (Self      : Program;
      PC        : State_Id;
      Text      : String;
      I         : Natural;
      Remaining : Lookahead) return Boolean
   is (Remaining = 0
       or else not Starts_Literal (Self, PC)
       or else (I < Text'Length
                and then Text (Text'First + I) = Literal (Self.Code (PC).Arg)
                and then Literal_Prefix
                           (Self,
                            Self.Code (PC).Next_1.Id,
                            Text,
                            I + 1,
                            Remaining - 1)))
   with
     Pre                =>
       (Static =>
          Links_Valid (Self)
          and then PC <= Self.Count
          and then I <= Text'Length),
     Subprogram_Variant => (Decreases => Remaining);

   procedure Lemma_Literal_Prefix
     (Self        : Program;
      PC          : State_Id;
      Text        : String;
      First, Last : Natural;
      Stop        : Live_State;
      Fuel        : Path_Steps;
      Remaining   : Lookahead)
   with
     Ghost              => Static,
     Pre                =>
       Links_Valid (Self)
       and then PC <= Self.Count
       and then Stop <= Self.Count
       and then Self.Code (Stop).Op = Accept_State
       and then First <= Last
       and then Last <= Text'Length
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   PC,
                   Stop,
                   Text,
                   First,
                   Last,
                   Fuel),
     Post               => Literal_Prefix (Self, PC, Text, First, Remaining),
     Subprogram_Variant => (Decreases => Remaining)
   is
   begin
      if Remaining > 0 and then Starts_Literal (Self, PC) then
         pragma Assert (First < Last and then Fuel > 0);
         Lemma_Literal_Prefix
           (Self,
            Self.Code (PC).Next_1.Id,
            Text,
            First + 1,
            Last,
            Stop,
            Fuel - 1,
            Remaining - 1);
      end if;
   end Lemma_Literal_Prefix;

   --  The required test and any following literals must occur
   --  together at the cut in every accepting path. If a split
   --  follows the test, at least one of its branches must be viable.
   function Key_Offset
     (Self : Program; Text : String; Whole : Boolean) return Natural
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self) and then Self.Valid and then Self.Key.Id /= 0,
     Post  =>
       (if NFA_Accepts (Self, Text, Whole)
        then
          (declare
             K    : constant Live_State := Self.Key.Id;
             Arg  : constant Operand := Self.Code (K).Arg;
             Next : constant State_Id := Self.Code (K).Next_1.Id;
             I    : constant Natural := Key_Offset'Result;
           begin
             I < Text'Length
             and then Matches_Byte (Self.Classes, Arg, Text (Text'First + I))
             and then Can_Enter (Self, Next, Text, I + 1, Whole)
             and then Literal_Prefix
                        (Self, Next, Text, I + 1, Lookahead'Last)))
   is
      K      : constant Live_State := Self.Key.Id;
      Next   : constant State_Id := Self.Code (K).Next_1.Id;
      W      : constant Path_Witness :=
        Witness (Self, Text, Whole, Original => True);
      Cut    : Natural;
      Prefix : Big_Integer;
   begin
      if not NFA_Accepts (Self, Text, Whole) then
         return 0;
      end if;
      pragma Assert (W.Stop < K);
      pragma Assert (Fragment_Closed (Self, K, K));
      Lemma_Path_Decompose
        (Image (Self.Code, Self.Classes),
         Self.Count,
         K,
         Self.Start,
         K,
         W.Stop,
         Text,
         W.First,
         W.Last,
         W.Fuel,
         Cut,
         Prefix);
      pragma Assert (Cut < W.Last and then Prefix < W.Fuel);
      Lemma_Can_Enter
        (Self,
         Next,
         Text,
         Cut + 1,
         Whole,
         True,
         W.Last,
         W.Stop,
         W.Fuel - Prefix);
      Lemma_Literal_Prefix
        (Self,
         Next,
         Text,
         Cut + 1,
         W.Last,
         W.Stop,
         W.Fuel - Prefix - 1,
         Lookahead'Last);
      return Cut;
   end Key_Offset;

   function Has_Key
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   with
     No_Inline,
     Global => null,
     Pre    =>
       (Static =>
          Internal_Valid (Self) and then Self.Valid and then Self.Key.Id /= 0),
     Post   =>
       (Static => (if NFA_Accepts (Self, Text, Whole) then Has_Key'Result))
   is
      K        : constant Live_State := Self.Key.Id;
      Arg      : constant Operand := Self.Code (K).Arg;
      C        : constant Character := Literal (Arg);
      Next     : constant State_Id := Self.Code (K).Next_1.Id;
      Paired   : constant Boolean :=
        Arg <= 255 and then Starts_Literal (Self, Next);
      Pair     : constant Initials :=
        (if Paired
         then Pair_Of (Arg, Self.Code (Next).Arg)
         else (others => C));
      I        : Natural := 0;
      Required : constant Natural := Key_Offset (Self, Text, Whole)
      with Ghost => Static;
   begin
      loop
         pragma Loop_Invariant (I <= Text'Length);
         pragma
           Loop_Invariant
             (Static =>
                (if NFA_Accepts (Self, Text, Whole) then I <= Required));
         pragma Loop_Variant (Increases => I);
         if Arg <= 255 then
            pragma
              Assert
                (Static =>
                   (if NFA_Accepts (Self, Text, Whole)
                    then Candidate (Text, Required, Pair, Paired)));
            --  Skip the chunk scan if the current position already
            --  satisfies the byte or byte-pair test.
            if not Candidate (Text, I, Pair, Paired) then
               I := Find_Byte (Text, I, Pair, Paired);
            end if;
         elsif I < Text'Length then
            pragma
              Assert
                (Static =>
                   (if NFA_Accepts (Self, Text, Whole)
                    then
                      Members (Self.Classes, Arg)
                        (Text (Text'First + Required))));
            I := Find_Class (Text, I, Members (Self.Classes, Arg));
         end if;
         pragma
           Assert
             (Static =>
                (if NFA_Accepts (Self, Text, Whole) then I <= Required));
         if I = Text'Length then
            return False;
         elsif (Next = 0
                or else Self.Code (Next).Op /= Split
                or else Can_Enter (Self, Next, Text, I + 1, Whole))
           and then Literal_Prefix (Self, Next, Text, I + 1, Lookahead'Last)
         then
            return True;
         end if;
         I := I + 1;
      end loop;
   end Has_Key;

   procedure Lemma_Choice (Self : Program; Text : String)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Byte_Choice (Self, Self.Restart.Id),
     Post  =>
       (declare
          PC : constant Live_State := Self.Restart.Id;
          W  : constant Path_Witness := Witness (Self, Text, False);
        begin
          (if NFA_Accepts (Self, Text, False)
           then
             First_Step (Self, Self.Code (PC).Next_1.Id, Text, W.First, False)
             or else First_Step
                       (Self, Next_2 (Self.Code (PC)), Text, W.First, False)))
   is
      W  : constant Path_Witness := Witness (Self, Text, False);
      PC : constant Live_State := Self.Restart.Id;
   begin
      if NFA_Accepts (Self, Text, False) then
         pragma Assert (W.Fuel > 0);
         Lemma_First_Step
           (Self,
            Self.Code (PC).Next_1.Id,
            Text,
            W.First,
            False,
            True,
            W.Last,
            W.Stop,
            W.Fuel);
         Lemma_First_Step
           (Self,
            Next_2 (Self.Code (PC)),
            Text,
            W.First,
            False,
            True,
            W.Last,
            W.Stop,
            W.Fuel);
      end if;
   end Lemma_Choice;

   function Literal_Branches (Self : Program; I : State_Id) return Boolean
   is (I /= 0
       and then Byte_Choice (Self, I)
       and then Self.Code (Self.Code (I).Next_1.Id).Arg <= 255
       and then Self.Code (Next_2 (Self.Code (I))).Arg <= 255)
   with Inline, Pre => (Static => I <= Self.Capacity);

   function Dual_Start (Self : Program) return Boolean
   is (declare
         Id   : constant Live_State := Self.Restart.Id;
         Next : constant State_Id := Self.Code (Id).Next_1.Id;
       begin
         (Starts_Literal (Self, Id) and then Literal_Branches (Self, Next))
         or else (Literal_Branches (Self, Id)
                  and then Starts_Literal (Self, Self.Code (Next).Next_1.Id)
                  and then Starts_Literal
                             (Self,
                              Self.Code (Next_2 (Self.Code (Id))).Next_1.Id)))
   with
     Inline,
     Pre =>
       (Static =>
          Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count);

   function Alternatives (Self : Program) return Initials
   is (declare
         Id   : constant Live_State := Self.Restart.Id;
         Next : constant Live_State := Self.Code (Id).Next_1.Id;
       begin
         (if Self.Code (Id).Op = Consume
          then
            (Literal (Self.Code (Id).Arg),
             Literal (Self.Code (Self.Code (Next).Next_1.Id).Arg),
             Literal (Self.Code (Id).Arg),
             Literal (Self.Code (Next_2 (Self.Code (Next))).Arg))
          else
            (declare
               Other : constant Live_State := Next_2 (Self.Code (Id));
             begin
               (Literal (Self.Code (Next).Arg),
                Literal (Self.Code (Self.Code (Next).Next_1.Id).Arg),
                Literal (Self.Code (Other).Arg),
                Literal (Self.Code (Self.Code (Other).Next_1.Id).Arg)))))
   with
     Inline,
     Pre =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Dual_Start (Self));

   --  Either choice can come first, or both branches can share
   --  their first byte. In either layout an accepting path must
   --  consume a complete pair before it can reach the stop state.
   procedure Lemma_Alternatives (Self : Program; Text : String)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self) and then Self.Valid and then Dual_Start (Self),
     Post  =>
       (if NFA_Accepts (Self, Text, False)
        then
          Candidate
            (Text,
             Witness (Self, Text, False).First,
             Alternatives (Self),
             True))
   is
      W  : constant Path_Witness := Witness (Self, Text, False);
      PC : constant Live_State := Self.Restart.Id;
      A  : constant Live_State := Self.Code (PC).Next_1.Id;
   begin
      if NFA_Accepts (Self, Text, False) then
         pragma Assert (W.Fuel > 0);
         if Self.Code (PC).Op = Consume then
            Lemma_Can_Follow
              (Self,
               PC,
               Text,
               W.First,
               False,
               True,
               W.Last,
               W.Stop,
               W.Fuel + 1);
            pragma Assert (Can_Follow (Self, PC, Text, W.First, False));
            pragma Assert (First_Step (Self, PC, Text, W.First, False));
         else
            declare
               B : constant Live_State := Next_2 (Self.Code (PC));
            begin
               Lemma_First_Step
                 (Self, A, Text, W.First, False, True, W.Last, W.Stop, W.Fuel);
               Lemma_First_Step
                 (Self, B, Text, W.First, False, True, W.Last, W.Stop, W.Fuel);
               Lemma_Can_Follow
                 (Self, A, Text, W.First, False, True, W.Last, W.Stop, W.Fuel);
               Lemma_Can_Follow
                 (Self, B, Text, W.First, False, True, W.Last, W.Stop, W.Fuel);
               pragma
                 Assert
                   ((First_Step (Self, A, Text, W.First, False)
                     and then Can_Follow (Self, A, Text, W.First, False))
                      or else (First_Step (Self, B, Text, W.First, False)
                               and then Can_Follow
                                          (Self, B, Text, W.First, False)));
            end;
         end if;
      end if;
   end Lemma_Alternatives;

   --  Return the common successor after exactly one byte. Zero
   --  indicates that the first instruction has no such simple shape.
   function Join_After_Byte (Self : Program) return State_Id
   is (declare
         PC : constant Live_State := Self.Restart.Id;
       begin
         (if Self.Code (PC).Op = Consume
          then Self.Code (PC).Next_1.Id
          elsif Byte_Choice (Self, PC)
            and then Self.Code (Self.Code (PC).Next_1.Id).Next_1.Id
                     = Self.Code (Next_2 (Self.Code (PC))).Next_1.Id
          then Self.Code (Self.Code (PC).Next_1.Id).Next_1.Id
          else 0))
   with
     Inline,
     Pre  =>
       (Static =>
          Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count),
     Post => (Static => Join_After_Byte'Result <= Self.Count);

   --  A search can test the exit of a loop before starting a probe.
   --  The latest successful start cannot traverse the back edge.
   function Repeated_Key (Self : Program) return Boolean
   is (declare
         Join : constant State_Id := Join_After_Byte (Self);
       begin
         Join /= 0
         and then Self.Code (Join).Op = Split
         and then Self.Code (Join).Next_1.Id = Self.Restart.Id
         and then Next_2 (Self.Code (Join)) = Self.Key.Id)
   with
     Inline,
     Pre =>
       (Static =>
          Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count);

   --  A leading literal loop may be entered at the split (zero
   --  required) or at the test (one required). Its exit must rule
   --  out the repeated byte even in search mode.
   function Leading_Split (Self : Program) return State_Id
   is (declare
         First : constant State_Id := Self.Code (Self.Restart.Id).Next_1.Id;
       begin
         (if Starts_Literal (Self, First)
          then Self.Code (First).Next_1.Id
          else First))
   with
     Inline,
     Pre  =>
       (Static =>
          Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count),
     Post => (Static => Leading_Split'Result <= Self.Count);

   function Has_Initial_Run (Self : Program) return Boolean
   is (Self.Restart.Id = Self.Start
       and then Self.Code (Self.Restart.Id).Op = At_Start
       and then (declare
                   PC : constant State_Id := Leading_Split (Self);
                 begin
                   PC /= 0
                   and then Self.Code (PC).Op = Split
                   and then (declare
                               Test : constant State_Id :=
                                 Self.Code (PC).Next_1.Id;
                               D    : constant State_Id :=
                                 Next_2 (Self.Code (PC));
                             begin
                               Starts_Literal (Self, Test)
                               and then Self.Code (Test).Next_1.Id = PC
                               and then Self.Code (Self.Restart.Id).Next_1.Id
                                        in PC | Test
                               and then D /= 0
                               and then Self.Code (D).Op in Consume | Split
                               and then not Can_Start_With
                                              (Self,
                                               D,
                                               Literal (Self.Code (Test).Arg),
                                               False,
                                               Split_Depth))))
   with
     Inline,
     Pre =>
       (Static =>
          Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count);

   function Bucket (C : Character) return Exit_Slot
   is (Character'Pos (C) mod Exit_Mask'Length)
   with Inline;

   function One_Exit (C : Character) return Exit_Mask
   with Inline, Post => (Static => One_Exit'Result (Bucket (C)))
   is
      Result : Exit_Mask := [others => False];
   begin
      Result (Bucket (C)) := True;
      return Result;
   end One_Exit;

   --  Only literals restrict this mask. A class, a nullable
   --  branch or a deeper split leaves the probe to Can_Start_With.
   function Exit_Filter
     (Self : Program; Id : State_Id; Depth : Natural) return Exit_Mask
   is (if Starts_Literal (Self, Id)
       then One_Exit (Literal (Self.Code (Id).Arg))
       elsif Id /= 0 and then Self.Code (Id).Op = Split and then Depth > 0
       then
         Exit_Filter (Self, Self.Code (Id).Next_1.Id, Depth - 1)
         or Exit_Filter (Self, Next_2 (Self.Code (Id)), Depth - 1)
       else Any_Exit)
   with
     Pre                =>
       (Static => Links_Valid (Self) and then Id <= Self.Count),
     Subprogram_Variant => (Decreases => Depth);

   --  Choose a filter at compile time. An anchored run can rule
   --  out a match in either mode. The other plans are search-only.
   function Plan_For (Self : Program) return Search_Plan
   is (if Has_Initial_Run (Self)
       then
         (declare
            Head : constant Cell := Self.Code (Leading_Split (Self));
          begin
            (Kind    => Initial_Run,
             Byte    => Literal (Self.Code (Head.Next_1.Id).Arg),
             Allowed => Exit_Filter (Self, Next_2 (Head), Split_Depth)))
       elsif Self.Key.Id /= 0 and then Repeated_Key (Self)
       then (Loop_Key, others => <>)
       elsif Dual_Start (Self)
       then (Paired_Choice, others => <>)
       else (General, others => <>));

   --  The bounded lookahead reads only instructions and classes.
   procedure Lemma_Same_Probe
     (Left, Right : Program; Id : State_Id; Byte : Character; Depth : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Links_Valid (Left)
       and then Links_Valid (Right)
       and then Left.Code = Right.Code
       and then Left.Classes = Right.Classes
       and then Id <= Left.Count
       and then Left.Count = Right.Count,
     Post               =>
       Can_Start_With (Left, Id, Byte, False, Depth)
       = Can_Start_With (Right, Id, Byte, False, Depth)
       and then Exit_Filter (Left, Id, Depth) = Exit_Filter (Right, Id, Depth),
     Subprogram_Variant => (Decreases => Depth)
   is
   begin
      if Depth > 0 and then Id /= 0 and then Left.Code (Id).Op = Split then
         Lemma_Same_Probe
           (Left, Right, Left.Code (Id).Next_1.Id, Byte, Depth - 1);
         Lemma_Same_Probe
           (Left, Right, Next_2 (Left.Code (Id)), Byte, Depth - 1);
      end if;
   end Lemma_Same_Probe;

   procedure Lemma_Plan_Stable (Self : Program) is
      Done : constant Program :=
        (Self with delta Plan => Plan_For (Self), Valid => True);
   begin
      pragma Assert (Join_After_Byte (Done) = Join_After_Byte (Self));
      pragma Assert (Repeated_Key (Done) = Repeated_Key (Self));
      pragma Assert (Dual_Start (Done) = Dual_Start (Self));
      pragma Assert (Leading_Split (Done) = Leading_Split (Self));
      if Leading_Split (Self) /= 0 then
         declare
            Head : constant Live_State := Leading_Split (Self);
            Test : constant State_Id := Self.Code (Head).Next_1.Id;
         begin
            if Test /= 0 then
               Lemma_Same_Probe
                 (Self,
                  Done,
                  Next_2 (Self.Code (Head)),
                  Literal (Self.Code (Test).Arg),
                  Split_Depth);
            end if;
         end;
      end if;
      pragma Assert (Has_Initial_Run (Done) = Has_Initial_Run (Self));
   end Lemma_Plan_Stable;

   procedure Lemma_Joined_Byte
     (Self : Program; Text : String; W : Path_Witness)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then NFA_Accepts (Self, Text, False)
       and then W = Witness (Self, Text, False)
       and then Join_After_Byte (Self) /= 0,
     Post  =>
       W.First < W.Last
       and then W.Fuel > 0
       and then Fragment_Path
                  (Image (Self.Code, Self.Classes),
                   Join_After_Byte (Self),
                   W.Stop,
                   Text,
                   W.First + 1,
                   W.Last,
                   W.Fuel)
   is
      PC   : constant Live_State := Self.Restart.Id;
      Join : constant Live_State := Join_After_Byte (Self);
      Code : constant Code_Array := Image (Self.Code, Self.Classes);
      Test : Live_State := PC;
   begin
      pragma Assert (W.Fuel > 0);
      if Byte_Choice (Self, PC) then
         Test := Self.Code (PC).Next_1.Id;
         if not Fragment_Path
                  (Code, Test, W.Stop, Text, W.First, W.Last, W.Fuel - 1)
         then
            Test := Next_2 (Self.Code (PC));
         end if;
         Lemma_Path_Monotone
           (Code, Test, W.Stop, Text, W.First, W.Last, W.Fuel - 1, W.Fuel);
      end if;
      pragma
        Assert (Code (Test).Op = Consume and then Code (Test).Next_1 = Join);
      pragma
        Assert
          (Fragment_Path (Code, Test, W.Stop, Text, W.First, W.Last, W.Fuel));
      Lemma_Path_Monotone
        (Code, Join, W.Stop, Text, W.First + 1, W.Last, W.Fuel - 1, W.Fuel);
   end Lemma_Joined_Byte;

   procedure Lemma_Loop_Key (Self : Program; Text : String)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Self.Plan.Kind = Loop_Key,
     Post  =>
       (if NFA_Accepts (Self, Text, False)
        then
          Witness (Self, Text, False).First < Text'Length - 1
          and then Matches_Byte
                     (Self.Classes,
                      Self.Code (Self.Key.Id).Arg,
                      Text
                        (Text'First
                         + (Witness (Self, Text, False).First + 1))))
   is
      W    : constant Path_Witness := Witness (Self, Text, False);
      Code : constant Code_Array := Image (Self.Code, Self.Classes);
   begin
      if NFA_Accepts (Self, Text, False) then
         Lemma_Joined_Byte (Self, Text, W);
         Lemma_No_Return
           (Code, Self.Restart.Id, Text, W, W.First + 1, W.Fuel, True);
         pragma
           Assert
             (Fragment_Path
                (Code,
                 Self.Key.Id,
                 W.Stop,
                 Text,
                 W.First + 1,
                 W.Last,
                 W.Fuel - 1));
         Lemma_First_Step
           (Self,
            Self.Key.Id,
            Text,
            W.First + 1,
            False,
            True,
            W.Last,
            W.Stop,
            W.Fuel);
      end if;
   end Lemma_Loop_Key;

   --  Keep the temporary masks off the stack on the literal and
   --  interval paths. Only a choice involving a class needs them.
   function Initial_Set (Classes : Class_Array; A, B : Operand) return Byte_Set
   is (Members (Classes, A) or Members (Classes, B))
   with No_Inline;

   function Try_Starts (Self : Program; Text : String) return Decision
   with
     No_Inline,
     Global => null,
     Pre    =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Self.Code (Self.Restart.Id).Op
                   not in At_Start | At_End | Accept_State),
     Post   =>
       (Static =>
          (if Try_Starts'Result /= Simulate
           then
             (Try_Starts'Result = Accept_Input)
             = NFA_Accepts (Self, Text, False)
           else Self.Valid and then Workspace_Size (Self) = Self.Count))
   is
      Has_Match  : constant Boolean := NFA_Accepts (Self, Text, False)
      with Ghost => Static;
      Hit_Start  : constant Natural := Witness (Self, Text, False).First
      with Ghost => Static;
      Start      : Natural := 0;
      Result     : Decision;
      Pair       : Initials := (others => Character'First);
      Set        : Byte_Set := Empty_Bytes;
      Scan       : Boolean;
      Use_Filter : Boolean := False;
      Starts     : Prefix_Filter := Any_Start;
      Last_Try   : Integer := -Probe_Gap;
      Second     : State_Id := 0;
      Paired     : Boolean := False;
      Follower   : constant State_Id :=
        (if Self.Plan.Kind = Loop_Key then Self.Key.Id else 0);
   begin
      if Follower /= 0 then
         Lemma_Loop_Key (Self, Text);
         Scan := False;
      elsif Self.Plan.Kind = Paired_Choice then
         Paired := True;
         Scan := True;
         Pair := Alternatives (Self);
         Lemma_Alternatives (Self, Text);
      elsif Self.Code (Self.Restart.Id).Op = Consume then
         Second := Second_Literal (Self);
         declare
            A : constant Operand := Self.Code (Self.Restart.Id).Arg;
         begin
            Scan := A <= 255 or else (Second = 0 and then A > Last_Mask);
            Pair := Pair_Of (A, A);
            Lemma_Pair (Self.Classes, A, A);
         end;
         if Second /= 0 then
            Lemma_Second (Self, Text);
            if Scan then
               Pair :=
                 (Pair.Left,
                  Literal (Self.Code (Second).Arg),
                  Pair.Left,
                  Literal (Self.Code (Second).Arg));
               Paired := True;
            end if;
         elsif not Scan then
            Set := Members (Self.Classes, Self.Code (Self.Restart.Id).Arg);
         end if;
      elsif Byte_Choice (Self, Self.Restart.Id) then
         declare
            A : constant Operand :=
              Self.Code (Self.Code (Self.Restart.Id).Next_1.Id).Arg;
            B : constant Operand :=
              Self.Code (Next_2 (Self.Code (Self.Restart.Id))).Arg;
         begin
            Lemma_Choice (Self, Text);
            Scan :=
              A not in 256 .. Last_Mask and then B not in 256 .. Last_Mask;
            if Scan then
               Pair := Pair_Of (A, B);
               Lemma_Pair (Self.Classes, A, B);
            else
               Set := Initial_Set (Self.Classes, A, B);
            end if;
         end;
      elsif Self.Code (Self.Restart.Id).Op = Split then
         pragma Assert (Static => not Direct_Only (Self));
         Starts := Filter_For (Self, Self.Restart.Id, Split_Depth);
         if Starts = Any_Start then
            --  An empty match at the last boundary suffices even for
            --  an end-anchored nullable pattern. A miss says nothing
            --  about earlier starts.
            return
              (if Try_At (Self, Text, False, Text'Length) = Accept_Input
               then Accept_Input
               else Simulate);
         end if;
         Lemma_Filter
           (Self,
            Self.Restart.Id,
            Split_Depth,
            Text,
            Witness (Self, Text, False),
            Witness (Self, Text, False).Fuel,
            Has_Match);
         Use_Filter := True;
         Scan := False;
      else
         pragma Assert (Static => not Direct_Only (Self));
         return Simulate;
      end if;
      pragma
        Assert
          (Static =>
             (if Has_Match
              then
                Hit_Start < Text'Length
                and then (if Scan
                          then Candidate (Text, Hit_Start, Pair, Paired))
                and then (if not Scan
                            and then Follower = 0
                            and then not Use_Filter
                            and then Second = 0
                          then Set (Text (Text'First + Hit_Start)))
                and then (if Use_Filter
                          then Possible (Starts, Text, Hit_Start))));
      --  Only forced runs in the last Probe_Length bytes can reset
      --  this budget. A failed guess restarts simulation.
      while Start < Text'Length loop
         pragma Loop_Variant (Increases => Start);
         pragma Loop_Invariant (Start <= Text'Length);
         pragma
           Loop_Invariant (Static => (if Has_Match then Hit_Start >= Start));
         if Follower /= 0 then
            exit when Start >= Text'Length - 1;
            Start :=
              Next_Byte
                (Self.Classes, Self.Code (Follower).Arg, Text, Start + 1);
            pragma
              Assert (Static => (if Has_Match then Start <= Hit_Start + 1));
            exit when Start = Text'Length;
            Start := Start - 1;
         elsif Scan and then Paired then
            Start := Find_Byte (Text, Start, Pair, Consecutive => True);
            pragma Assert (Static => (if Has_Match then Hit_Start >= Start));
         elsif Scan then
            Start := Find_Byte (Text, Start, Pair);
            pragma Assert (Static => (if Has_Match then Hit_Start >= Start));
         elsif Use_Filter then
            Start := Find_Possible (Text, Start, Starts);
            pragma Assert (Static => (if Has_Match then Hit_Start >= Start));
         elsif Second = 0 then
            Start := Find_Class (Text, Start, Set);
            pragma Assert (Static => (if Has_Match then Hit_Start >= Start));
         end if;
         exit when Start = Text'Length;
         --  For a class followed by a literal, scan for the literal
         --  and test class membership just before each occurrence.
         if Second /= 0 and then not Scan then
            declare
               Byte     : constant Character :=
                 Literal (Self.Code (Second).Arg);
               Next_Pos : constant Natural :=
                 Find_Byte (Text, Start + 1, (others => Byte));
            begin
               pragma
                 Assert
                   (Static =>
                      (if Has_Match
                       then
                         Candidate
                           (Text, Hit_Start + 1, (others => Byte), False)));
               pragma
                 Assert
                   (Static => (if Has_Match then Next_Pos <= Hit_Start + 1));
               exit when Next_Pos = Text'Length;
               Start := Next_Pos - 1;
            end;
         end if;
         if Second = 0
           or else Scan
           or else Matches_Byte
                     (Self.Classes,
                      Self.Code (Self.Restart.Id).Arg,
                      Text (Text'First + Start))
         then
            Result :=
              Try_At
                (Self,
                 Text,
                 False,
                 Start,
                 Extend => Last_Try <= Start - Probe_Gap);
            Last_Try := Start;
            if Result /= Reject then
               return Result;
            end if;
         end if;
         pragma Assert (Static => (if Has_Match then Hit_Start > Start));
         Start := Start + 1;
      end loop;
      pragma Assert (Static => not Has_Match);
      return Reject;
   end Try_Starts;

   subtype Narrow_Bit is Positive range 1 .. 64;

   --  A state set of up to 64 bits fits in eight bytes. Short records
   --  seldom repeat a transition enough to repay building a table.
   function Cacheable (Self : Program; Text : String) return Boolean
   is (Text'Length >= 96 and then Self.Count <= Narrow_Bit'Last)
   with Inline;

   --  Try cached simulation first on repeated groups. A byte loop
   --  and a block with a fixed end have their own direct scans. A
   --  mismatch on the first byte can avoid cache setup altogether.
   function Cache_First
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   is (Cacheable (Self, Text)
       and then (Whole or else Self.Code (Self.Restart.Id).Op = At_Start)
       and then Self.Block.Head = 0
       and then (for some I in 1 .. Self.Count =>
                   Self.Code (I).Op = Split
                   and then Self.Code (I).Next_1.Id > I
                   and then Self.Code (Self.Code (I).Next_1.Id).Next_1.Id /= I)
       and then not Direct_Only (Self)
       and then (declare
                   PC   : constant Live_State := Entry_For (Self, Whole);
                   Step : constant State_Id :=
                     (if Self.Code (PC).Op = At_Start
                      then Self.Code (PC).Next_1.Id
                      else PC);
                 begin
                   Can_Enter (Self, Step, Text, 0, Whole)))
   with Pre => (Static => Internal_Valid (Self) and then Self.Valid);

   --  On an accepting path the repeated byte cannot take the
   --  exit. Every copy in the initial run must therefore be used,
   --  and the next byte, if present, must pass the exit test.
   procedure Lemma_Initial_Run
     (Self           : Program;
      Text           : String;
      Whole          : Boolean;
      PC, Test, Dest : Live_State;
      After          : Natural)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Has_Initial_Run (Self)
       and then PC = Leading_Split (Self)
       and then Test = Self.Code (PC).Next_1.Id
       and then Dest = Next_2 (Self.Code (PC))
       and then After <= Text'Length
       and then (for all I in 0 .. After - 1 =>
                   Text (Text'First + I) = Literal (Self.Code (Test).Arg))
       and then (if After < Text'Length
                 then
                   Text (Text'First + After)
                   /= Literal (Self.Code (Test).Arg)),
     Post  =>
       (if NFA_Accepts (Self, Text, Whole)
        then
          (Self.Code (Self.Restart.Id).Next_1.Id = PC or else After > 0)
          and then (if After < Text'Length
                    then
                      Can_Start_With
                        (Self,
                         Dest,
                         Text (Text'First + After),
                         False,
                         Split_Depth)))
   is
      W     : constant Path_Witness := Witness (Self, Text, Whole);
      A     : constant Live_State := Self.Code (Self.Restart.Id).Next_1.Id;
      Code  : constant Code_Array := Image (Self.Code, Self.Classes);
      Byte  : constant Character := Literal (Self.Code (Test).Arg);
      Fuel  : Path_Steps := W.Fuel;
      First : Natural := 0;
   begin
      if not NFA_Accepts (Self, Text, Whole) then
         return;
      end if;
      pragma Assert (Self.Start = Self.Restart.Id and W.First = 0);
      pragma Assert (Fuel > 0);
      Fuel := Fuel - 1;
      pragma Assert (Fragment_Path (Code, A, W.Stop, Text, 0, W.Last, Fuel));
      if A /= PC then
         pragma Assert (A = Test and then Fuel > 0);
         pragma Assert (W.Last > 0 and then Text (Text'First) = Byte);
         pragma Assert (After > 0);
         Fuel := Fuel - 1;
         First := 1;
      end if;
      pragma
        Assert (Fragment_Path (Code, PC, W.Stop, Text, First, W.Last, Fuel));
      for I in First .. After - 1 loop
         pragma Loop_Invariant (I <= W.Last);
         pragma
           Loop_Invariant
             (Fragment_Path (Code, PC, W.Stop, Text, I, W.Last, Fuel));
         pragma Assert (Fuel > 0);
         if Fragment_Path (Code, Dest, W.Stop, Text, I, W.Last, Fuel - 1) then
            Lemma_Start_Byte
              (Self,
               Dest,
               Text,
               I,
               False,
               W.Last,
               W.Stop,
               Fuel - 1,
               Split_Depth);
         end if;
         pragma
           Assert
             (Fragment_Path (Code, Test, W.Stop, Text, I, W.Last, Fuel - 1));
         pragma Assert (Fuel > 1);
         Fuel := Fuel - 2;
      end loop;
      if After < Text'Length then
         pragma Assert (After <= W.Last);
         pragma
           Assert
             (Fragment_Path (Code, PC, W.Stop, Text, After, W.Last, Fuel));
         pragma Assert (Fuel > 0);
         pragma
           Assert
             (not Fragment_Path
                    (Code, Test, W.Stop, Text, After, W.Last, Fuel - 1));
         Lemma_Start_Byte
           (Self,
            Dest,
            Text,
            After,
            False,
            W.Last,
            W.Stop,
            Fuel - 1,
            Split_Depth);
      end if;
   end Lemma_Initial_Run;

   procedure Lemma_Exit_Filter
     (Self : Program; Id : State_Id; C : Character; Depth : Natural)
   with
     Ghost              => Static,
     Pre                => Links_Valid (Self) and then Id <= Self.Count,
     Post               =>
       (if Can_Start_With (Self, Id, C, False, Depth)
        then Exit_Filter (Self, Id, Depth) (Bucket (C))),
     Subprogram_Variant => (Decreases => Depth)
   is
   begin
      if Id /= 0 and then Self.Code (Id).Op = Split and then Depth > 0 then
         Lemma_Exit_Filter (Self, Self.Code (Id).Next_1.Id, C, Depth - 1);
         Lemma_Exit_Filter (Self, Next_2 (Self.Code (Id)), C, Depth - 1);
      end if;
   end Lemma_Exit_Filter;

   --  Check at most 32 bytes so a long run is not scanned twice.
   --  True leaves matching to the normal path at its original start.
   function Begins
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   with
     Inline,
     Pre  =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Self.Plan.Kind = Initial_Run),
     Post =>
       (Static => (if NFA_Accepts (Self, Text, Whole) then Begins'Result))
   is
      Limit : constant := 32;
      A     : constant Live_State := Self.Code (Self.Restart.Id).Next_1.Id;
      PC    : constant Live_State := Leading_Split (Self);
      Test  : constant Live_State := Self.Code (PC).Next_1.Id;
      Dest  : constant Live_State := Next_2 (Self.Code (PC));
      Byte  : constant Character := Self.Plan.Byte;
   begin
      for I in Text'Range loop
         if Text (I) /= Byte then
            Lemma_Initial_Run
              (Self, Text, Whole, PC, Test, Dest, I - Text'First);
            Lemma_Exit_Filter (Self, Dest, Text (I), Split_Depth);
            return
              (A = PC or else I > Text'First)
              and then Self.Plan.Allowed (Bucket (Text (I)))
              and then Can_Start_With
                         (Self, Dest, Text (I), False, Split_Depth);
         end if;
         exit when I - Text'First = Limit - 1;
         pragma
           Loop_Invariant
             (Static => (for all J in Text'First .. I => Text (J) = Byte));
      end loop;
      return True;
   end Begins;

   function Try_Direct
     (Self : Program; Text : String; Whole : Boolean) return Decision
   with
     Global => null,
     Pre    => (Static => Internal_Valid (Self)),
     Post   =>
       (Static =>
          (if Try_Direct'Result /= Simulate
           then
             (Try_Direct'Result = Accept_Input)
             = NFA_Accepts (Self, Text, Whole)
           else Self.Valid and then Workspace_Size (Self) = Self.Count))
   is
   begin
      if not Self.Valid then
         return Reject;
      elsif Self.Final.Id /= 0
        and then (Whole or else Self.Final.Id = 3)
        and then (Text'Length = 0
                  or else not Matches_Byte
                                (Self.Classes,
                                 Self.Code (Self.Final.Id).Arg,
                                 Text (Text'Last)))
      then
         Lemma_Final (Self, Text, Whole);
         return Reject;
      elsif Self.Plan.Kind = Initial_Run
        and then not Begins (Self, Text, Whole)
      then
         return Reject;
      elsif Self.Key.Id /= 0 and then not Has_Key (Self, Text, Whole) then
         return Reject;
      elsif Whole or else Self.Code (Self.Restart.Id).Op = At_Start then
         if Cache_First (Self, Text, Whole) then
            return Simulate;
         end if;
         return Try_At (Self, Text, Whole, 0);
      elsif Self.Code (Self.Restart.Id).Op = At_End then
         return Try_At (Self, Text, False, Text'Length);
      elsif Self.Code (Self.Restart.Id).Op = Accept_State then
         Lemma_Model_Entry (Self, Text, False, 0);
         pragma
           Assert
             (Static => Accepting (Self, Model_States (Self, Text, False, 0)));
         return Accept_Input;
      else
         return Try_Starts (Self, Text);
      end if;
   end Try_Direct;

   --  Compact state sets for a lazy DFA local to this call.
   type Snapshot is array (Narrow_Bit) of Boolean with Pack;
   Empty_Snapshot : constant Snapshot := [others => False];

   function Expand (Value : Snapshot; Bound : State_Id) return State_Set
   with
     Ghost => Static,
     Post  =>
       (for all I in State_Id =>
          Expand'Result (I)
          = (I in 1 .. Bound and then I in Narrow_Bit and then Value (I)))
   is
   begin
      return
        [for I in State_Id =>
           I in 1 .. Bound and then I in Narrow_Bit and then Value (I)];
   end Expand;

   function Save (Items : Sparse_Set) return Snapshot
   with
     Inline,
     Pre  =>
       (Static =>
          Sparse_Valid (Items, Items.Capacity)
          and then Items.Capacity <= Narrow_Bit'Last
          and then not View (Items) (0)),
     Post => (Static => Expand (Save'Result, Items.Capacity) = View (Items))
   is
      Value : Snapshot := Empty_Snapshot;
   begin
      for I in 1 .. Items.Length loop
         Value := [Value with delta Items.Dense (I).Id => True];
         pragma
           Loop_Invariant
             (Static =>
                (for all K in 1 .. Items.Capacity =>
                   Value (K)
                   = (Contains (Items, K) and then Items.Index (K).Id <= I)));
      end loop;
      return Value;
   end Save;

   --  Rebuild the sparse set and its acceptance flag in the same
   --  scan. Intermediate search vertices cannot be accepting.
   procedure Restore
     (Self  : Program;
      Items : in out Sparse_Set;
      Value : Snapshot;
      Seen  : out Boolean)
   with
     Pre  =>
       (Static =>
          Sparse_Valid (Items, Self.Count)
          and then Self.Count <= Self.Capacity
          and then Self.Count <= Narrow_Bit'Last),
     Post =>
       (Static =>
          Sparse_Valid (Items, Self.Count)
          and then View (Items) = Expand (Value, Self.Count)
          and then Seen = Accepting (Self, View (Items)))
   is
   begin
      Clear (Items, Self.Count);
      Seen := False;
      for I in 1 .. Self.Count loop
         if Value (I) then
            Include (Items, I, Self.Count);
            Seen := Seen or else Self.Code (I).Op = Accept_State;
         end if;
         pragma Loop_Invariant (Static => Sparse_Valid (Items, Self.Count));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in State_Id =>
                   View (Items) (J) = (J in 1 .. I and then Value (J))));
         pragma
           Loop_Invariant
             (Static =>
                Seen
                = (for some J in 1 .. I =>
                     Value (J) and then Self.Code (J).Op = Accept_State));
      end loop;
   end Restore;

   --  Only interior destinations are cached. Start and end assertions
   --  at the two outer boundaries use the ordinary sparse closure.
   function Transition
     (Self : Program; Whole : Boolean; Before : State_Set; C : Character)
      return State_Set
   is (Model_Closure
         (Self, Model_Step (Self, Before, C, not Whole), False, False))
   with Ghost => Static;

   --  The cached and sparse steps differ only in the handling of the
   --  closure. Both consume the byte and reinsert the search start.
   procedure Seed_Step
     (Self  : Program;
      Whole : Boolean;
      C     : Character;
      Items : in out Sparse_Set)
   with
     Inline_Always,
     Pre  =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Sparse_Valid (Items, Self.Count)),
     Post =>
       (Static =>
          Sparse_Valid (Items, Self.Count)
          and then View (Items)
                   = Model_Step (Self, View (Items'Old), C, not Whole)
          and then (if not Whole and then Items.Length = 1
                    then
                      (for all Id in 1 .. Self.Count =>
                         View (Items) (Id) = (Id = Self.Start))))
   is
   begin
      Advance (Self, C, Items);
      if not Whole then
         Include (Items, Self.Start, Self.Count);
         pragma Assert (Static => View (Items) (Self.Start));
         pragma Assert (Static => Contains (Items, Self.Start));
         pragma
           Assert
             (Static =>
                (if Items.Length = 1 then Items.Dense (1).Id = Self.Start));
      end if;
   end Seed_Step;

   --  The sparse and cached simulators can use different views or
   --  different representatives of a byte class. In either case the
   --  same source must witness each target in both computations.
   procedure Lemma_Same_Targets
     (Self        : Program;
      Whole       : Boolean;
      Left, Right : State_Set;
      A, B        : Character)
   with
     Ghost => Static,
     Pre   =>
       (for all Target in State_Id =>
          (for all Source in 1 .. Self.Count =>
             Consumes_To (Self, Left, A, Source, Target)
             = Consumes_To (Self, Right, B, Source, Target))),
     Post  =>
       Model_Step (Self, Left, A, not Whole)
       = Model_Step (Self, Right, B, not Whole)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Consumes_To);
   begin
      pragma
        Assert
          (for all Target in State_Id =>
             (for some Source in 1 .. Self.Count =>
                Consumes_To (Self, Left, A, Source, Target))
             = (for some Source in 1 .. Self.Count =>
                  Consumes_To (Self, Right, B, Source, Target)));
   end Lemma_Same_Targets;

   procedure Lemma_Step_Equal
     (Self : Program; Whole : Boolean; Left, Right : State_Set; C : Character)
   with
     Ghost => Static,
     Pre   => Left = Right,
     Post  =>
       Model_Step (Self, Left, C, not Whole)
       = Model_Step (Self, Right, C, not Whole)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Matches_Byte);
   begin
      pragma
        Assert
          (for all Source in 1 .. Self.Count =>
             Left (Source) = Right (Source));
      Lemma_Same_Targets (Self, Whole, Left, Right, C, C);
   end Lemma_Step_Equal;

   procedure Lemma_Transition_Equal
     (Self : Program; Whole : Boolean; Left, Right : State_Set; C : Character)
   with
     Ghost => Static,
     Pre   => Left = Right,
     Post  =>
       Transition (Self, Whole, Left, C) = Transition (Self, Whole, Right, C)
   is
      A : constant State_Set := Model_Step (Self, Left, C, not Whole);
      B : constant State_Set := Model_Step (Self, Right, C, not Whole);
   begin
      Lemma_Step_Equal (Self, Whole, Left, Right, C);
      Lemma_Reach_Extensional (Self, A, B, False, False, Self.Count);
   end Lemma_Transition_Equal;

   procedure Interior_Step
     (Self  : Program;
      Whole : Boolean;
      C     : Character;
      Items : in out Sparse_Set;
      Seen  : out Boolean)
   with
     Inline,
     Pre  =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Sparse_Valid (Items, Self.Count)),
     Post =>
       (Static =>
          Sparse_Valid (Items, Self.Count)
          and then not View (Items) (0)
          and then View (Items) = Transition (Self, Whole, View (Items'Old), C)
          and then Seen = Accepting (Self, View (Items)))
   is
      Seeds : constant State_Set :=
        Model_Step (Self, View (Items), C, not Whole)
      with Ghost => Static;
   begin
      Seed_Step (Self, Whole, C, Items);
      pragma Assert (Static => View (Items) = Seeds);
      Lemma_Reach_Extensional
        (Self, View (Items), Seeds, False, False, Self.Count);
      Sparse_Closure (Self, False, False, Items, Seen);
   end Interior_Step;

   --  A whole match cannot restart. For a search anchored at the
   --  start, the only restart after the first byte is a disabled
   --  start assertion. Neither can consume another byte on its own.
   function Exhausted
     (Self : Program; Whole : Boolean; Items : Sparse_Set) return Boolean
   is (if Whole
       then Items.Length = 0
       else
         Items.Length = 1
         and then Items.Dense (1).Id = Self.Start
         and then Self.Code (Self.Start).Op = At_Start)
   with
     Inline,
     Pre  =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Sparse_Valid (Items, Self.Count)),
     Post =>
       (Static =>
          (if Exhausted'Result
           then
             (Whole or else Self.Code (Self.Start).Op = At_Start)
             and then (for all I in 1 .. Self.Count =>
                         not (View (Items) (I)
                              and then Self.Code (I).Op = Consume))));

   procedure Lemma_Exhausted
     (Self : Program; Text : String; Whole : Boolean; Offset : Natural)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Offset < Text'Length
       and then (Whole or else Self.Code (Self.Start).Op = At_Start)
       and then (for all I in 1 .. Self.Count =>
                   not (Model_States (Self, Text, Whole, Offset) (I)
                        and then Self.Code (I).Op = Consume)),
     Post  =>
       (for all J in Offset + 1 .. Text'Length =>
          not Accepting (Self, Model_States (Self, Text, Whole, J)))
   is
   begin
      for K in Offset .. Text'Length - 1 loop
         pragma
           Loop_Invariant
             (for all I in 1 .. Self.Count =>
                not (Model_States (Self, Text, Whole, K) (I)
                     and then Self.Code (I).Op = Consume));
         pragma
           Loop_Invariant
             (for all J in Offset + 1 .. K =>
                not Accepting (Self, Model_States (Self, Text, Whole, J)));
         declare
            Seeds : constant State_Set :=
              Model_Step
                (Self,
                 Model_States (Self, Text, Whole, K),
                 Text (Text'First + K),
                 not Whole);
            Final : constant Boolean := K = Text'Length - 1;
         begin
            pragma
              Assert
                (for all I in 1 .. Self.Count =>
                   Seeds (I) = (not Whole and I = Self.Start));
            pragma Assert (Epsilon_Closed (Self, Seeds, False, Final));
            Lemma_Closed_Reach (Self, Seeds, Seeds, False, Final, Self.Count);
            pragma
              Assert
                (Model_States (Self, Text, Whole, K + 1)
                   = Model_Closure (Self, Seeds, False, Final));
            pragma
              Assert
                (for all I in 1 .. Self.Count =>
                   (if Model_States (Self, Text, Whole, K + 1) (I)
                    then Seeds (I)));
         end;
      end loop;
   end Lemma_Exhausted;

   --  Bytes interchangeable at every consume instruction induce the
   --  same transition from every set of states. Build the alphabet
   --  lazily. If a new class would exceed its budget, return to the
   --  sparse simulator at the current input position.
   function Interchangeable (Self : Program; A, B : Character) return Boolean
   is (for all I in 1 .. Self.Count =>
         (if Self.Code (I).Op = Consume
          then
            Matches_Byte (Self.Classes, Self.Code (I).Arg, A)
            = Matches_Byte (Self.Classes, Self.Code (I).Arg, B)))
   with Pre => (Static => Self.Count <= Self.Capacity);

   subtype Symbol is Natural range 0 .. 15;
   type Labels is array (Character) of Symbol with Component_Size => 8;
   type Examples is array (Symbol) of Character;
   type Symbols is record
      Last   : Symbol := 0;
      Label  : Labels := [others => 0];
      Sample : Examples := [others => Character'First];
   end record;

   function Valid_Symbols (Self : Program; Index : Symbols) return Boolean
   is (for all C in Character =>
         Index.Label (C) <= Index.Last
         and then (if Index.Label (C) /= 0
                   then
                     Interchangeable
                       (Self, Index.Sample (Index.Label (C)), C)))
   with Ghost => Static, Pre => Self.Count <= Self.Capacity;

   procedure Classify (Self : Program; Index : in out Symbols; B : Character)
   with
     No_Inline,
     Pre  =>
       (Static =>
          Self.Count <= Self.Capacity and then Valid_Symbols (Self, Index)),
     Post =>
       (Static =>
          Valid_Symbols (Self, Index)
          and then Index.Last >= Index.Last'Old
          and then (for all I in 1 .. Index.Last'Old =>
                      Index.Sample (I) = Index.Sample'Old (I)))
   is
   begin
      for I in 1 .. Index.Last loop
         if Interchangeable (Self, Index.Sample (I), B) then
            Index.Label (B) := I;
            return;
         end if;
      end loop;
      if Index.Last < Symbol'Last then
         Index.Last := Index.Last + 1;
         Index.Label (B) := Index.Last;
         Index.Sample (Index.Last) := B;
      end if;
   end Classify;

   procedure Lemma_Interchangeable
     (Self : Program; Whole : Boolean; Before : State_Set; A, B : Character)
   with
     Ghost => Static,
     Pre   =>
       Self.Count <= Self.Capacity and then Interchangeable (Self, A, B),
     Post  =>
       Transition (Self, Whole, Before, A)
       = Transition (Self, Whole, Before, B)
   is
      X : constant State_Set := Model_Step (Self, Before, A, not Whole);
      Y : constant State_Set := Model_Step (Self, Before, B, not Whole);
   begin
      Lemma_Same_Targets (Self, Whole, Before, Before, A, B);
      Lemma_Reach_Extensional (Self, X, Y, False, False, Self.Count);
   end Lemma_Interchangeable;

   --  Name each distinct set of active states once. Vertices stay
   --  fixed until this call ends. Zero denotes a missing transition.
   --  Index by symbol first so its row can be found before the
   --  preceding byte has determined the vertex. Four bits per entry
   --  keep a complete row in 64 bits.
   subtype Vertex is Natural range 0 .. 15;
   subtype Live_Vertex is Vertex range 1 .. Vertex'Last;
   type Row is array (Vertex) of Vertex with Component_Size => 4;
   type Transitions is array (Symbol) of Row;
   type Subsets is array (Live_Vertex) of Snapshot;
   type Cache is record
      Last   : Live_Vertex := 1;
      States : Subsets := [others => Empty_Snapshot];
      Next   : Transitions := [others => [others => 0]];
   end record;

   --  Store only interior transitions. In a search, an accepting
   --  vertex has no exits, so a sequence of hits cannot skip a match.
   function Valid_Move
     (Self           : Program;
      Whole          : Boolean;
      Index          : Symbols;
      Source, Target : Snapshot;
      Key            : Symbol) return Boolean
   is (Key in 1 .. Index.Last
       and then (Whole
                 or else not Accepting (Self, Expand (Source, Self.Count)))
       and then Expand (Target, Self.Count)
                = Transition
                    (Self,
                     Whole,
                     Expand (Source, Self.Count),
                     Index.Sample (Key)))
   with Ghost => Static;

   function Valid_Cache
     (Self : Program; Whole : Boolean; Index : Symbols; Table : Cache)
      return Boolean
   is (for all K in Symbol =>
         (for all I in Vertex =>
            (declare
               D : constant Vertex := Table.Next (K) (I);
             begin
               (if D /= 0
                then
                  I in 1 .. Table.Last
                  and then D <= Table.Last
                  and then Valid_Move
                             (Self,
                              Whole,
                              Index,
                              Table.States (I),
                              Table.States (D),
                              K)))))
   with Ghost => Static;

   --  Classify may assign a label or choose a representative for a
   --  new symbol. Stored edges depend only on older representatives.
   procedure Lemma_Extend_Index
     (Self : Program; Whole : Boolean; Before, After : Symbols; Table : Cache)
   with
     Ghost => Static,
     Pre   =>
       Valid_Cache (Self, Whole, Before, Table)
       and then Before.Last <= After.Last
       and then (for all K in 1 .. Before.Last =>
                   Before.Sample (K) = After.Sample (K)),
     Post  => Valid_Cache (Self, Whole, After, Table)
   is
   begin
      pragma
        Assert
          (for all K in Symbol =>
             (for all I in Vertex =>
                (if Table.Next (K) (I) /= 0
                 then
                   K in 1 .. After.Last
                   and then Before.Sample (K) = After.Sample (K))));
   end Lemma_Extend_Index;

   --  At most one new vertex per miss. Preserve all earlier numbers
   --  so every saved edge remains valid when we extend the table.
   procedure Remember
     (Self   : Program;
      Whole  : Boolean;
      Index  : Symbols;
      Table  : in out Cache;
      Active : in out Live_Vertex;
      Key    : Symbol;
      Target : Snapshot)
   with
     No_Inline,
     Pre  =>
       (Static =>
          Valid_Cache (Self, Whole, Index, Table)
          and then Table.Last < Vertex'Last
          and then Active in 1 .. Table.Last
          and then Valid_Move
                     (Self, Whole, Index, Table.States (Active), Target, Key)),
     Post =>
       (Static =>
          Valid_Cache (Self, Whole, Index, Table)
          and then Active in 1 .. Table.Last
          and then Table.States (Active) = Target)
   is
      Id : Vertex := 0;
   begin
      for I in 1 .. Table.Last loop
         pragma Loop_Invariant (Static => Id = 0);
         if Table.States (I) = Target then
            Id := I;
            exit;
         end if;
      end loop;
      if Id = 0 then
         Table.Last := Table.Last + 1;
         Id := Table.Last;
         Table.States (Id) := Target;
         pragma Assert (Static => Valid_Cache (Self, Whole, Index, Table));
      end if;
      pragma Assert (Static => Id in 1 .. Table.Last);
      pragma Assert (Static => Table.States (Id) = Target);
      Table.Next (Key) (Active) := Id;
      pragma
        Assert
          (Static =>
             (for all I in Vertex =>
                (declare
                   D : constant Vertex := Table.Next (Key) (I);
                 begin
                   (if D /= 0
                    then
                      I in 1 .. Table.Last
                      and then D <= Table.Last
                      and then Valid_Move
                                 (Self,
                                  Whole,
                                  Index,
                                  Table.States (I),
                                  Table.States (D),
                                  Key)))));
      Active := Id;
   end Remember;

   function No_Earlier_Match
     (Self : Program; Text : String; Whole : Boolean; Offset : Natural)
      return Boolean
   is (Whole
       or else (for all I in 0 .. Offset =>
                  (if I < Offset
                   then
                     not Accepting
                           (Self, Model_States (Self, Text, Whole, I)))))
   with Ghost => Static, Pre => Offset <= Text'Length;

   --  Follow known transitions until a missing edge or the last byte.
   --  An unknown symbol gives a miss through the empty row zero.
   procedure Cached_Run
     (Self   : Program;
      Text   : String;
      Whole  : Boolean;
      Index  : Symbols;
      Table  : Cache;
      Active : in out Live_Vertex;
      Offset : in out Natural)
   with
     No_Inline,
     Pre  =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Offset < Text'Length
          and then Valid_Symbols (Self, Index)
          and then (Active in 1 .. Table.Last
                    and then Valid_Cache (Self, Whole, Index, Table))
          and then Expand (Table.States (Active), Self.Count)
                   = Model_States (Self, Text, Whole, Offset)
          and then No_Earlier_Match (Self, Text, Whole, Offset)),
     Post =>
       (Static =>
          Offset in Offset'Old .. Text'Length - 1
          and then Active in 1 .. Table.Last
          and then Expand (Table.States (Active), Self.Count)
                   = Model_States (Self, Text, Whole, Offset)
          and then No_Earlier_Match (Self, Text, Whole, Offset))
   is
   begin
      for I in Text'First + Offset .. Text'Last - 1 loop
         pragma Loop_Invariant (Offset <= I - Text'First);
         pragma Loop_Invariant (Static => Active in 1 .. Table.Last);
         pragma
           Loop_Invariant
             (Static =>
                Expand (Table.States (Active), Self.Count)
                = Model_States (Self, Text, Whole, I - Text'First));
         pragma
           Loop_Invariant
             (Static => No_Earlier_Match (Self, Text, Whole, I - Text'First));
         declare
            B       : constant Character := Text (I);
            Key     : constant Symbol := Index.Label (B);
            Item    : constant Vertex := Table.Next (Key) (Active);
            At_Byte : constant Natural := I - Text'First
            with Ghost => Static;
         begin
            if Item = 0 then
               Offset := I - Text'First;
               return;
            end if;
            pragma
              Assert
                (Static =>
                   Valid_Move
                     (Self,
                      Whole,
                      Index,
                      Table.States (Active),
                      Table.States (Item),
                      Key));
            pragma
              Assert
                (Static =>
                   Expand (Table.States (Active), Self.Count)
                   = Model_States (Self, Text, Whole, At_Byte));
            Lemma_Transition_Equal
              (Self,
               Whole,
               Expand (Table.States (Active), Self.Count),
               Model_States (Self, Text, Whole, At_Byte),
               Index.Sample (Key));
            Lemma_Interchangeable
              (Self,
               Whole,
               Model_States (Self, Text, Whole, At_Byte),
               Index.Sample (Key),
               B);
            Active := Item;
            pragma
              Assert
                (Static =>
                   Expand (Table.States (Active), Self.Count)
                   = Model_States (Self, Text, Whole, At_Byte + 1));
            pragma
              Assert
                (Static => No_Earlier_Match (Self, Text, Whole, At_Byte + 1));
         end;
      end loop;
      Offset := Text'Length - 1;
   end Cached_Run;

   procedure Accelerate
     (Self    : Program;
      Text    : String;
      Whole   : Boolean;
      Current : in out Sparse_Set;
      Seen    : in out Boolean;
      Offset  : out Natural)
   with
     No_Inline,
     Pre  =>
       (Static =>
          Internal_Valid (Self)
          and then Self.Valid
          and then Self.Count <= Narrow_Bit'Last
          and then Text'Length > 0
          and then Sparse_Valid (Current, Self.Count)
          and then not View (Current) (0)
          and then View (Current) = Model_States (Self, Text, Whole, 0)
          and then Seen = Accepting (Self, View (Current))),
     Post =>
       (Static =>
          Offset < Text'Length
          and then Sparse_Valid (Current, Self.Count)
          and then Seen = Accepting (Self, View (Current))
          and then View (Current) = Model_States (Self, Text, Whole, Offset)
          and then (if not Whole
                    then
                      (for all Earlier in 0 .. Offset =>
                         (if Earlier < Offset
                          then
                            not Accepting
                                  (Self,
                                   Model_States
                                     (Self, Text, Whole, Earlier))))))
   is
      Table       : Cache;
      Index       : Symbols;
      Active      : Live_Vertex := 1;
      --  A bounded number of misses limits the work of saving and
      --  restoring sets when the text has few repeated transitions.
      Miss_Budget : constant := 32;
      Misses      : Natural := 0;
   begin
      Offset := 0;
      Table.States (Active) := Save (Current);
      loop
         pragma Loop_Invariant (Offset < Text'Length);
         pragma Loop_Invariant (Misses <= Miss_Budget);
         pragma
           Loop_Variant
             (Increases =>
                Rank (Offset, Index.Label (Text (Text'First + Offset))));
         pragma Loop_Invariant (Static => Valid_Symbols (Self, Index));
         pragma Loop_Invariant (Static => Sparse_Valid (Current, Self.Count));
         pragma
           Loop_Invariant
             (Static =>
                (Active in 1 .. Table.Last
                 and then Valid_Cache (Self, Whole, Index, Table)));
         --  Compare both representations to the consumed prefix.
         --  Zero cache hits need no restoration of the sparse set.
         pragma
           Loop_Invariant
             (Static =>
                Expand (Table.States (Active), Self.Count)
                = Model_States (Self, Text, Whole, Offset));
         pragma
           Loop_Invariant
             (Static =>
                View (Current) = Model_States (Self, Text, Whole, Offset));
         pragma
           Loop_Invariant (Static => Seen = Accepting (Self, View (Current)));
         pragma
           Loop_Invariant
             (Static => No_Earlier_Match (Self, Text, Whole, Offset));
         exit when
           Offset = Text'Length - 1
           or else (not Whole and then Seen)
           or else Misses = Miss_Budget
           or else Table.Last = Vertex'Last
           or else Exhausted (Self, Whole, Current);

         --  An unseen byte may give an immediate hit after classification.
         --  Retry there first. A known byte here requires an ordinary step.
         if Index.Label (Text (Text'First + Offset)) = 0 then
            declare
               Before : constant Symbols := Index
               with Ghost => Static;
            begin
               Classify (Self, Index, Text (Text'First + Offset));
               Lemma_Extend_Index (Self, Whole, Before, Index, Table);
            end;
            exit when Index.Label (Text (Text'First + Offset)) = 0;
         else
            Misses := Misses + 1;
            declare
               B    : constant Character := Text (Text'First + Offset);
               Key  : constant Symbol := Index.Label (B);
               C    : constant Character := Index.Sample (Key);
               Next : Snapshot;
            begin
               pragma
                 Assert
                   (Static =>
                      View (Current)
                      = Expand (Table.States (Active), Self.Count));
               Lemma_Transition_Equal
                 (Self,
                  Whole,
                  View (Current),
                  Expand (Table.States (Active), Self.Count),
                  C);
               Lemma_Transition_Equal
                 (Self,
                  Whole,
                  View (Current),
                  Model_States (Self, Text, Whole, Offset),
                  C);
               Lemma_Interchangeable
                 (Self, Whole, Model_States (Self, Text, Whole, Offset), C, B);
               Interior_Step (Self, Whole, C, Current, Seen);
               Next := Save (Current);
               Remember (Self, Whole, Index, Table, Active, Key, Next);
               pragma
                 Assert
                   (Static =>
                      Expand (Table.States (Active), Self.Count)
                      = View (Current));
               Offset := Offset + 1;
               pragma
                 Assert
                   (Static =>
                      View (Current)
                      = Model_States (Self, Text, Whole, Offset));
               pragma
                 Assert
                   (Static =>
                      Expand (Table.States (Active), Self.Count)
                      = Model_States (Self, Text, Whole, Offset));
               pragma
                 Assert
                   (Static => No_Earlier_Match (Self, Text, Whole, Offset));
            end;
         end if;
         declare
            Start : constant Natural := Offset;
         begin
            Cached_Run (Self, Text, Whole, Index, Table, Active, Offset);
            if Start /= Offset then
               Restore (Self, Current, Table.States (Active), Seen);
               pragma
                 Assert
                   (Static =>
                      View (Current)
                      = Model_States (Self, Text, Whole, Offset));
            end if;
         end;
      end loop;
   end Accelerate;

   --  One unfolding of the model after a sparse step. A state set
   --  equal to the mathematical image has the same epsilon closure.
   procedure Lemma_Next_States
     (Self   : Program;
      Text   : String;
      Whole  : Boolean;
      Offset : Natural;
      Seeds  : State_Set)
   with
     Ghost => Static,
     Pre   =>
       Offset < Text'Length
       and then Seeds
                = Model_Step
                    (Self,
                     Model_States (Self, Text, Whole, Offset),
                     Text (Text'First + Offset),
                     not Whole),
     Post  =>
       Model_States (Self, Text, Whole, Offset + 1)
       = Model_Closure (Self, Seeds, False, Offset + 1 = Text'Length)
   is
      Expected : constant State_Set :=
        Model_Step
          (Self,
           Model_States (Self, Text, Whole, Offset),
           Text (Text'First + Offset),
           not Whole);
   begin
      Lemma_Reach_Extensional
        (Self, Seeds, Expected, False, Offset + 1 = Text'Length, Self.Count);
      pragma
        Assert
          (Model_States (Self, Text, Whole, Offset + 1)
             = Model_Closure
                 (Self, Expected, False, Offset + 1 = Text'Length));
   end Lemma_Next_States;

   --  At the last boundary the result is exactly the current hit.
   --  A search may stop at any earlier hit.
   procedure Lemma_Stop
     (Self   : Program;
      Text   : String;
      Whole  : Boolean;
      Offset : Natural;
      Seen   : Boolean)
   with
     Ghost => Static,
     Pre   =>
       Internal_Valid (Self)
       and then Self.Valid
       and then Offset <= Text'Length
       and then Seen
                = Accepting (Self, Model_States (Self, Text, Whole, Offset))
       and then No_Earlier_Match (Self, Text, Whole, Offset)
       and then (Offset = Text'Length or else (Seen and not Whole)),
     Post  => Seen = NFA_Accepts (Self, Text, Whole)
   is
   begin
      if not Whole and not Seen then
         pragma
           Assert
             (for all I in 0 .. Text'Length =>
                not Accepting (Self, Model_States (Self, Text, Whole, I)));
      end if;
   end Lemma_Stop;

   procedure Run_With
     (Self    : Program;
      Text    : String;
      Whole   : Boolean;
      Current : in out Sparse_Set;
      Found   : out Boolean)
   with
     Global => null,
     Pre    =>
       (Static =>
          Internal_Valid (Self) and then Sparse_Valid (Current, Self.Count)),
     Post   =>
       (Static =>
          Found = NFA_Accepts (Self, Text, Whole)
          and then Sparse_Valid (Current, Self.Count))
   is
      Offset  : Natural := 0;
      Seen    : Boolean;
      Filter  : Byte_Set := Empty_Bytes;
      Initial : constant State_Set := Model_Start (Self)
      with Ghost => Static;
   begin
      if not Self.Valid then
         Found := False;
         return;
      end if;
      Clear (Current, Self.Count);
      Include (Current, Self.Start, Self.Count);
      pragma Assert (Static => View (Current) = Initial);
      Lemma_Reach_Extensional
        (Self, View (Current), Initial, True, Text'Length = 0, Self.Count);
      Sparse_Closure (Self, True, Text'Length = 0, Current, Seen);
      pragma
        Assert
          (Static =>
             View (Current)
             = Model_Closure (Self, Initial, True, Text'Length = 0));
      pragma
        Assert
          (Static => View (Current) = Model_States (Self, Text, Whole, 0));
      if not Whole and then Self.Code (Self.Start).Op /= At_Start then
         Filter := First_Bytes (Self, Current);
      end if;
      if Cacheable (Self, Text) then
         Accelerate (Self, Text, Whole, Current, Seen, Offset);
         --  When the cache fills early, a fixed start can still make
         --  a deterministic decision. Keep the exact sparse state on
         --  an inconclusive probe.
         if not Seen
           and then Offset < Text'Length / 2
           and then not Exhausted (Self, Whole, Current)
           and then Cache_First (Self, Text, Whole)
         then
            pragma
              Assert
                (Static =>
                   Whole or else Self.Code (Self.Restart.Id).Op = At_Start);
            pragma
              Assert
                (Static =>
                   (if NFA_Accepts (Self, Text, Whole)
                    then Witness (Self, Text, Whole).First = 0));
            case Try_At (Self, Text, Whole, 0) is
               when Accept_Input =>
                  Found := True;
                  return;

               when Reject       =>
                  Found := False;
                  return;

               when Simulate     =>
                  null;
            end case;
         end if;
      end if;
      loop
         pragma Loop_Invariant (Offset <= Text'Length);
         pragma Loop_Variant (Decreases => Text'Length - Offset);
         pragma Loop_Invariant (Static => Sparse_Valid (Current, Self.Count));
         pragma
           Loop_Invariant (Static => Seen = Accepting (Self, View (Current)));
         pragma
           Loop_Invariant
             (Static =>
                View (Current) = Model_States (Self, Text, Whole, Offset));
         pragma
           Loop_Invariant
             (Static => No_Earlier_Match (Self, Text, Whole, Offset));
         if Offset = Text'Length or else (Seen and not Whole) then
            pragma
              Assert
                (Static =>
                   Seen
                   = Accepting
                       (Self, Model_States (Self, Text, Whole, Offset)));
            Lemma_Stop (Self, Text, Whole, Offset, Seen);
            Found := Seen;
            return;
         end if;
         if Exhausted (Self, Whole, Current) then
            Lemma_Exhausted (Self, Text, Whole, Offset);
            Found := False;
            return;
         end if;
         declare
            Expected_Seeds : constant State_Set :=
              Model_Step
                (Self,
                 Model_States (Self, Text, Whole, Offset),
                 Text (Text'First + Offset),
                 not Whole)
            with Ghost => Static;
         begin
            Lemma_Step_Equal
              (Self,
               Whole,
               View (Current),
               Model_States (Self, Text, Whole, Offset),
               Text (Text'First + Offset));
            Seed_Step (Self, Whole, Text (Text'First + Offset), Current);
            pragma Assert (Static => View (Current) = Expected_Seeds);
            Lemma_Next_States (Self, Text, Whole, Offset, View (Current));
            pragma
              Assert
                (Static => No_Earlier_Match (Self, Text, Whole, Offset + 1));
            Offset := Offset + 1;
            pragma
              Assert
                (Static =>
                   Model_States (Self, Text, Whole, Offset)
                   = Model_Closure
                       (Self, View (Current), False, Offset = Text'Length));
            --  The only seed is the restart state. This also covers
            --  a byte transition that returned to the start itself.
            if not Whole
              and then Current.Length = 1
              and then Self.Code (Self.Start).Op /= At_Start
            then
               pragma
                 Assert
                   (Static =>
                      (for all Id in 1 .. Self.Count =>
                         View (Current) (Id) = (Id = Self.Start)));
               while Offset < Text'Length
                 and then not Filter (Text (Text'First + Offset))
               loop
                  pragma Loop_Invariant (Offset <= Text'Length);
                  pragma Loop_Invariant (Offset >= Offset'Loop_Entry);
                  pragma Loop_Variant (Decreases => Text'Length - Offset);
                  pragma Loop_Invariant (Static => Offset > 0);
                  pragma
                    Loop_Invariant
                      (Static =>
                         Model_States (Self, Text, False, Offset)
                         = Model_Closure
                             (Self,
                              View (Current),
                              False,
                              Offset = Text'Length));
                  pragma
                    Loop_Invariant
                      (Static => No_Earlier_Match (Self, Text, Whole, Offset));
                  pragma
                    Assert
                      (Static =>
                         not Accepting
                               (Self, Model_States (Self, Text, False, 0)));
                  Lemma_Skip_One (Self, Text, Offset, View (Current));
                  pragma
                    Assert
                      (Static =>
                         No_Earlier_Match (Self, Text, Whole, Offset + 1));
                  Offset := Offset + 1;
               end loop;
            end if;
            declare
               Reached : constant State_Set :=
                 Model_Closure
                   (Self, View (Current), False, Offset = Text'Length)
               with Ghost => Static;
            begin
               pragma
                 Assert
                   (Static =>
                      Reached = Model_States (Self, Text, Whole, Offset));
               Sparse_Closure
                 (Self, False, Offset = Text'Length, Current, Seen);
               pragma Assert (Static => View (Current) = Reached);
            end;
         end;
      end loop;
   end Run_With;

   function Run_Sparse
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   with
     Global => null,
     Pre    => Internal_Valid (Self),
     Post   => (Static => Run_Sparse'Result = NFA_Accepts (Self, Text, Whole))
   is
      Current : Sparse_Set (Self.Count);
      Found   : Boolean;
   begin
      Lemma_Empty_Count (View (Current), Self.Count);
      Run_With (Self, Text, Whole, Current, Found);
      pragma Assert (Static => Sparse_Valid (Current, Self.Count));
      return Found;
   end Run_Sparse;

   function Run (Self : Program; Text : String; Whole : Boolean) return Boolean
   with
     Inline,
     Global => null,
     Pre    => Internal_Valid (Self),
     Post   => (Static => Run'Result = NFA_Accepts (Self, Text, Whole))
   is
      Result : constant Decision := Try_Direct (Self, Text, Whole);
   begin
      return
        (if Result = Simulate
         then Run_Sparse (Self, Text, Whole)
         else Result = Accept_Input);
   end Run;

   procedure Search_With
     (Self  : Program;
      Text  : String;
      Work  : in out Matcher;
      Found : out Boolean) is
   begin
      case Try_Direct (Self, Text, False) is
         when Simulate     =>
            Run_With (Self, Text, False, Work.Current, Found);

         when Accept_Input =>
            Found := True;

         when Reject       =>
            Found := False;
      end case;
   end Search_With;

   procedure Full_Match_With
     (Self  : Program;
      Text  : String;
      Work  : in out Matcher;
      Found : out Boolean) is
   begin
      case Try_Direct (Self, Text, True) is
         when Simulate     =>
            Run_With (Self, Text, True, Work.Current, Found);

         when Accept_Input =>
            Found := True;

         when Reject       =>
            Found := False;
      end case;
   end Full_Match_With;

   function Search (Self : Program; Text : String) return Boolean
   is (Run (Self, Text, False));
   function Full_Match (Self : Program; Text : String) return Boolean
   is (Run (Self, Text, True));
end Spark_Re_Trees.Matching;
