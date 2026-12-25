--  Syntax trees and their span semantics. This is the shared vocabulary of
--  the parser and the matcher: the parser produces a tree, the matcher
--  compiles one, and neither refers to the other's entities.

with Spark_Re_Common; use Spark_Re_Common;

generic
   Max_Nodes : Positive := 512;
package Spark_Re_Trees with SPARK_Mode, Always_Terminates is

   subtype Node_Id is Natural range 0 .. Max_Nodes;
   subtype Live_Node is Node_Id range 1 .. Max_Nodes;
   type Node_Kind is
     (Empty_Node,
      Bytes_Node,
      Start_Node,
      End_Node,
      Concat_Node,
      Alt_Node,
      Repeat_Node);
   type Node is record
      --  Most nodes have no byte set. For Is_Class, Slot points
      --  into the tree's class table. Slot zero denotes a wildcard.
      --  Low and Literal can suggest interval endpoints. The compiler
      --  verifies the suggestion before using it. For a repetition
      --  Low and High are its two bounds.
      Left, Right : Node_Id;
      Slot        : Node_Id;
      Kind        : Node_Kind;
      Unlimited   : Boolean;
      Is_Class    : Boolean;
      Literal     : Character;
      Low, High   : Natural range 0 .. Max_Repetition;
   end record
   with Pack, Alignment => 4;
   Blank : constant Node :=
     (Kind                      => Empty_Node,
      Slot                      => 0,
      Literal                   => Character'First,
      Low | High | Left | Right => 0,
      Unlimited | Is_Class      => False);
   function Single (C : Character) return Byte_Set
   with
     Global => null,
     Post   =>
       (Static => (for all B in Character => Single'Result (B) = (C = B)));
   --  A small buffer has room for at least two nodes per pattern
   --  byte. Each explicit byte class spans at least three bytes.
   --  In the full buffer the pattern can be longer than the array,
   --  so a class is indexed by the id of its node instead.
   function Mask_Space (Capacity : Live_Node) return Node_Id
   is (if Capacity = Max_Nodes then Capacity else Capacity / 6);
   type Masks_Array is array (Live_Node range <>) of Byte_Set;
   type Node_Array is array (Live_Node range <>) of Node;
   type Tree
     (Capacity : Live_Node;
      Masks    : Node_Id)
   is record
      Data    : Node_Array (1 .. Capacity);
      Classes : Masks_Array (1 .. Masks);
   end record;

   function Class_Bytes (Nodes : Tree; N : Node) return Byte_Set
   is (if N.Slot in Nodes.Classes'Range
       then Nodes.Classes (N.Slot)
       else [others => True])
   with Inline;

   function Alphabet (Nodes : Tree; N : Node) return Byte_Set
   is (if N.Is_Class then Class_Bytes (Nodes, N) else Single (N.Literal))
   with Inline;
   --  The semantic tree is total on Live_Node. No actual read or write
   --  extends beyond the chosen syntax buffer.
   function Get (Nodes : Tree; Id : Live_Node) return Node
   is (if Id <= Nodes.Capacity then Nodes.Data (Id) else Blank)
   with Inline, Global => null;
   --  Inspect a branch without copying a byte set into a recursive frame.
   function Kind_Of (Nodes : Tree; Id : Live_Node) return Node_Kind
   is (if Id <= Nodes.Capacity then Nodes.Data (Id).Kind else Empty_Node)
   with Inline, Global => null;

   function Same_Classes (A, B : Tree) return Boolean
   is (A.Masks = B.Masks and then A.Classes = B.Classes)
   with Ghost => Static;
   function Same_Node (A, B : Tree; I : Live_Node) return Boolean
   is (Get (A, I) = Get (B, I)
       and then Alphabet (A, Get (A, I)) = Alphabet (B, Get (B, I)))
   with Ghost => Static;

   function Node_Valid (N : Node; Before : Node_Id) return Boolean
   is (N.Left <= Before
       and then N.Right <= Before
       and then (case N.Kind is
                   when Concat_Node | Alt_Node => N.Left > 0 and N.Right > 0,
                   when Repeat_Node            =>
                     N.Left > 0 and (N.Unlimited or N.Low <= N.High),
                   when others                 => True))
   with Ghost => Static;

   function Tree_Valid (Nodes : Tree) return Boolean
   is (for all Id in Live_Node => Node_Valid (Get (Nodes, Id), Id - 1))
   with Ghost => Static;

   --  Byte tests are leaves, and only leaves can need a class mask.
   function Byte_Nodes (Nodes : Tree; Last : Node_Id) return Node_Id
   is (if Last = 0
       then 0
       else
         Byte_Nodes (Nodes, Last - 1)
         + Boolean'Pos (Get (Nodes, Last).Kind = Bytes_Node))
   with
     Ghost              => Static,
     Post               => Byte_Nodes'Result <= Last,
     Subprogram_Variant => (Decreases => Last);

   procedure Lemma_Byte_Nodes (A, B : Tree; Prefix, Last : Node_Id)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Last),
     Pre                =>
       Prefix <= Last
       and then (for all I in 1 .. Prefix =>
                   (Get (A, I).Kind = Bytes_Node)
                   = (Get (B, I).Kind = Bytes_Node)),
     Post               =>
       Byte_Nodes (A, Prefix) <= Byte_Nodes (B, Last)
       and then (if Prefix = Last
                 then Byte_Nodes (A, Prefix) = Byte_Nodes (B, Last));

   --  Spans use offsets in the whole input, not Ada array indices.
   function Matches
     (Nodes : Tree; Id : Live_Node; Text : String; First, Last : Natural)
      return Boolean
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes) and First <= Last and Last <= Text'Length,
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Natural'(Max_Repetition + 1),
        Decreases => Natural'(Max_Repetition + 1),
        Decreases => Last - First);

   function Repeated_Matches
     (Nodes       : Tree;
      Id          : Live_Node;
      Text        : String;
      First, Last : Natural;
      Low, High   : Natural;
      Unlimited   : Boolean) return Boolean
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and Get (Nodes, Id).Kind = Repeat_Node
       and First <= Last
       and Last <= Text'Length
       and Low <= Max_Repetition
       and High <= Max_Repetition
       and (Unlimited or Low <= High),
     Subprogram_Variant =>
       (Decreases => Id,
        Decreases => Low,
        Decreases => High,
        Decreases => Last - First);

   function Matches
     (Nodes : Tree; Id : Live_Node; Text : String; First, Last : Natural)
      return Boolean
   is (case Get (Nodes, Id).Kind is
         when Empty_Node  => First = Last,
         when Bytes_Node  =>
           First < Last
           and then Last - First = 1
           and then Alphabet (Nodes, Get (Nodes, Id))
                      (Text (Text'First + First)),
         when Start_Node  => First = Last and First = 0,
         when End_Node    => First = Last and Last = Text'Length,
         when Concat_Node =>
           (for some Middle in First .. Last =>
              Matches (Nodes, Get (Nodes, Id).Left, Text, First, Middle)
              and then Matches
                         (Nodes, Get (Nodes, Id).Right, Text, Middle, Last)),
         when Alt_Node    =>
           Matches (Nodes, Get (Nodes, Id).Left, Text, First, Last)
           or else Matches (Nodes, Get (Nodes, Id).Right, Text, First, Last),
         when Repeat_Node =>
           Repeated_Matches
             (Nodes,
              Id,
              Text,
              First,
              Last,
              Get (Nodes, Id).Low,
              Get (Nodes, Id).High,
              Get (Nodes, Id).Unlimited));

   --  Mandatory copies may be empty. After the lower bound is met,
   --  unbounded repetition omits empty copies and advances on each copy.
   function Repeated_Matches
     (Nodes       : Tree;
      Id          : Live_Node;
      Text        : String;
      First, Last : Natural;
      Low, High   : Natural;
      Unlimited   : Boolean) return Boolean
   is (if Low > 0
       then
         (for some Middle in First .. Last =>
            Matches (Nodes, Get (Nodes, Id).Left, Text, First, Middle)
            and then Repeated_Matches
                       (Nodes,
                        Id,
                        Text,
                        Middle,
                        Last,
                        Low - 1,
                        (if Unlimited then High else High - 1),
                        Unlimited))
       elsif First = Last
       then True
       elsif Unlimited
       then
         (for some Middle in First + 1 .. Last =>
            Matches (Nodes, Get (Nodes, Id).Left, Text, First, Middle)
            and then Repeated_Matches
                       (Nodes, Id, Text, Middle, Last, 0, High, True))
       elsif High > 0
       then
         (for some Middle in First .. Last =>
            Matches (Nodes, Get (Nodes, Id).Left, Text, First, Middle)
            and then Repeated_Matches
                       (Nodes, Id, Text, Middle, Last, 0, High - 1, False))
       else False);

   procedure Lemma_Empty_Repetition
     (Nodes     : Tree;
      Id        : Live_Node;
      Text      : String;
      Position  : Natural;
      Low, High : Natural;
      Unlimited : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (Nodes)
       and Get (Nodes, Id).Kind = Repeat_Node
       and Position <= Text'Length
       and Low <= Max_Repetition
       and High <= Max_Repetition
       and (Unlimited or Low <= High),
     Post               =>
       Repeated_Matches
         (Nodes, Id, Text, Position, Position, Low, High, Unlimited)
       = (Low = 0
          or else Matches
                    (Nodes, Get (Nodes, Id).Left, Text, Position, Position)),
     Subprogram_Variant => (Decreases => Low);

   function Nullable
     (Nodes : Tree; Id : Live_Node; At_Start, At_End : Boolean) return Boolean
   is (case Get (Nodes, Id).Kind is
         when Empty_Node  => True,
         when Bytes_Node  => False,
         when Start_Node  => At_Start,
         when End_Node    => At_End,
         when Concat_Node =>
           Nullable (Nodes, Get (Nodes, Id).Left, At_Start, At_End)
           and then Nullable (Nodes, Get (Nodes, Id).Right, At_Start, At_End),
         when Alt_Node    =>
           Nullable (Nodes, Get (Nodes, Id).Left, At_Start, At_End)
           or else Nullable (Nodes, Get (Nodes, Id).Right, At_Start, At_End),
         when Repeat_Node =>
           Get (Nodes, Id).Low = 0
           or else Nullable (Nodes, Get (Nodes, Id).Left, At_Start, At_End))
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant => (Decreases => Id);

   --  The tree's own language: the whole input, or some span of it.
   function Tree_Accepts
     (Nodes : Tree; Root : Live_Node; Text : String; Whole : Boolean)
      return Boolean
   is (if Whole
       then Matches (Nodes, Root, Text, 0, Text'Length)
       else
         (for some First in 0 .. Text'Length =>
            (for some Last in First .. Text'Length =>
               Matches (Nodes, Root, Text, First, Last))))
   with Ghost => Static, Pre => Tree_Valid (Nodes);

   procedure Lemma_Nullable
     (Nodes : Tree; Id : Live_Node; Text : String; Position : Natural)
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes) and Position <= Text'Length,
     Post               =>
       Matches (Nodes, Id, Text, Position, Position)
       = Nullable (Nodes, Id, Position = 0, Position = Text'Length),
     Subprogram_Variant => (Decreases => Id);

   procedure Repetition_Middle
     (Nodes                  : Tree;
      Id                     : Live_Node;
      Text                   : String;
      First, Last, Low, High : Natural;
      Unlimited              : Boolean;
      Middle                 : out Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then First <= Last
       and then Last <= Text'Length
       and then Low <= Max_Repetition
       and then High <= Max_Repetition
       and then (Unlimited or Low <= High)
       and then (Low > 0 or First < Last)
       and then Repeated_Matches
                  (Nodes, Id, Text, First, Last, Low, High, Unlimited),
     Post  =>
       Middle in First .. Last
       and then (if Low = 0 and Unlimited then Middle > First)
       and then Matches (Nodes, Get (Nodes, Id).Left, Text, First, Middle)
       and then Repeated_Matches
                  (Nodes,
                   Id,
                   Text,
                   Middle,
                   Last,
                   (if Low > 0 then Low - 1 else 0),
                   (if Unlimited then High else High - 1),
                   Unlimited);

   --  The compiler can omit excess copies when the body is itself
   --  closed under concatenation. Keep node identifiers and all edges
   --  intact. Only the quantifier at the requested node may change.
   function Reduced (Nodes : Tree; Id : Live_Node) return Node
   with
     Inline_Always,
     Global => null,
     Pre    => (Static => Tree_Valid (Nodes)),
     Post   =>
       (Static =>
          Node_Valid (Reduced'Result, Id - 1)
          and then Reduced'Result.Kind = Get (Nodes, Id).Kind
          and then Reduced'Result.Left = Get (Nodes, Id).Left
          and then Reduced'Result.Right = Get (Nodes, Id).Right
          and then (if Get (Nodes, Id).Kind /= Repeat_Node
                    then Reduced'Result = Get (Nodes, Id)));

   procedure Lemma_Reduced
     (Nodes : Tree; Id : Live_Node; Text : String; First, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Get (Nodes, Id).Kind = Repeat_Node
       and then First <= Last
       and then Last <= Text'Length,
     Post  =>
       (declare
          R : constant Node := Reduced (Nodes, Id);
        begin
          Matches (Nodes, Id, Text, First, Last)
          = Repeated_Matches
              (Nodes, Id, Text, First, Last, R.Low, R.High, R.Unlimited));

private
   --  Shared by delimited spans and loops on a negated byte.
   function Find_One
     (Text : String; First, Limit : Natural; Byte : Character) return Natural
   with
     Inline,
     Global => null,
     Pre    => (Static => First <= Limit and then Limit <= Text'Length),
     Post   =>
       (Static =>
          Find_One'Result in First .. Limit
          and then (for all I in First .. Find_One'Result - 1 =>
                      Text (Text'First + I) /= Byte)
          and then (if Find_One'Result < Limit
                    then Text (Text'First + Find_One'Result) = Byte));

end Spark_Re_Trees;
