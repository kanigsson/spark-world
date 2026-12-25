--  The NFA: instruction programs, the Thompson-style tree compiler, and the
--  simulator, together with their proof that a compiled program accepts
--  exactly the language of the tree it was built from. Nothing here mentions
--  pattern syntax; the parser supplies a tree and that is the whole contract.

generic
   Max_States : Positive := 4_096;
package Spark_Re_Trees.Matching with SPARK_Mode, Always_Terminates is

   --  A default-initialized Program is well formed and rejects every input,
   --  so the facade can hand one back on a compile failure without seeing
   --  the instruction representation.
   subtype Program_Capacity is Positive range 1 .. Max_States;
   type Program
     (Capacity       : Program_Capacity;
      Class_Capacity : Node_Id)
   is
     private
   with
     Default_Initial_Condition =>
       Well_Formed (Program) and not Is_Valid (Program);

   function Is_Valid (Self : Program) return Boolean
   with Global => null;
   function State_Count (Self : Program) return Natural
   with Global => null, Post => State_Count'Result <= Self.Capacity;
   --  Every emitted edge stays within the compiled prefix, and successful
   --  programs have a live entry point.
   function Well_Formed (Self : Program) return Boolean
   with Ghost, Global => null;

   procedure Invalidate (Self : out Program)
   with
     Global => null,
     Post   =>
       Well_Formed (Self) and not Is_Valid (Self) and State_Count (Self) = 0;

   --  Declarative semantics of the compiled NFA, including absolute anchors
   --  and restart at every text boundary for search.
   function NFA_Accepts
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   with Ghost => Static, Global => null;

   function Search (Self : Program; Text : String) return Boolean
   with
     Inline_Always,
     Global => null,
     Post   => (if not Is_Valid (Self) then not Search'Result);
   pragma
     Postcondition (Static => Search'Result = NFA_Accepts (Self, Text, False));

   function Full_Match (Self : Program; Text : String) return Boolean
   with
     Inline_Always,
     Global => null,
     Post   => (if not Is_Valid (Self) then not Full_Match'Result);
   pragma
     Postcondition
       (Static => Full_Match'Result = NFA_Accepts (Self, Text, True));

   --  Workspace_Size returns zero if the direct path suffices for all
   --  inputs in both modes, or the compiled state count otherwise.
   --  Using the full state count is always valid.
   subtype Workspace_Capacity is Natural range 0 .. Max_States;
   function Workspace_Size (Self : Program) return Workspace_Capacity
   with
     Global => null,
     Post   =>
       Workspace_Size'Result = 0
       or else Workspace_Size'Result = State_Count (Self);

   type Matcher (Capacity : Workspace_Capacity) is limited private
   with Default_Initial_Condition => True;
   function Matcher_Valid (Work : Matcher) return Boolean
   with Ghost => Static, Global => null;
   procedure Initialize (Work : out Matcher)
   with Global => null, Post => (Static => Matcher_Valid (Work));

   procedure Search_With
     (Self  : Program;
      Text  : String;
      Work  : in out Matcher;
      Found : out Boolean)
   with
     Inline_Always,
     Global => null,
     Pre    =>
       Work.Capacity = State_Count (Self)
       or else Work.Capacity = Workspace_Size (Self);
   pragma Precondition (Static => Matcher_Valid (Work));
   pragma
     Postcondition
       (Static => Matcher_Valid (Work) and then Found = Search (Self, Text));

   procedure Full_Match_With
     (Self  : Program;
      Text  : String;
      Work  : in out Matcher;
      Found : out Boolean)
   with
     Inline_Always,
     Global => null,
     Pre    =>
       Work.Capacity = State_Count (Self)
       or else Work.Capacity = Workspace_Size (Self);
   pragma Precondition (Static => Matcher_Valid (Work));
   pragma
     Postcondition
       (Static =>
          Matcher_Valid (Work) and then Found = Full_Match (Self, Text));

   --  Certificate that Self is the program Compile_Tree builds for
   --  (Nodes, Root). Its definition is private to the body: a client carries
   --  this certificate from the compiler to the correctness theorem without
   --  ever seeing the instruction layout it describes.
   function Tree_Compiled
     (Nodes : Tree; Root : Live_Node; Self : Program) return Boolean
   with Ghost => Static, Pre => Tree_Valid (Nodes);

   --  Instruction count before the accepting state. Saturate at Max_States
   --  since at least one slot is always reserved for the accepting state.
   subtype Size_Bound is
     Long_Long_Integer range 0 .. Long_Long_Integer (Max_States);
   function Slots (Nodes : Tree; Root : Live_Node) return Size_Bound
   with Global => null, Subprogram_Variant => (Decreases => Root);
   pragma Precondition (Static => Tree_Valid (Nodes));

   --  Work counts visits to syntax nodes, including empty subtrees which
   --  need no slots. One past the limit stands for any larger cost.
   Max_Expansions : constant := 65_536;
   subtype Work_Count is Positive range 1 .. Max_Expansions + 1;
   function Expansions_Needed
     (Nodes : Tree; Root : Live_Node) return Work_Count
   with
     Ghost              => Static,
     Global             => null,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant => (Decreases => Root);

   function Masks_Through (Nodes : Tree; Last : Node_Id) return Node_Id
   with
     Ghost              => Static,
     Global             => null,
     Post               => Masks_Through'Result <= Last,
     Subprogram_Variant => (Decreases => Last);

   function Class_Count (Nodes : Tree; Root : Live_Node) return Node_Id
   with
     Global => null,
     Post   =>
       (Static =>
          Class_Count'Result = Masks_Through (Nodes, Root)
          and then Class_Count'Result <= Byte_Nodes (Nodes, Root));

   procedure Compile_Tree
     (Nodes  : Tree;
      Root   : Live_Node;
      Result : out Program;
      Status : out Compile_Status)
   with
     Global => null,
     Always_Terminates,
     Post   =>
       Is_Valid (Result) = (Status = Success)
       and Well_Formed (Result)
       and Status in Success | State_Limit | Expansion_Limit;
   pragma Precondition (Static => Tree_Valid (Nodes));
   pragma
     Postcondition
       (Static =>
          (if Status = Expansion_Limit
           then Expansions_Needed (Nodes, Root) > Max_Expansions)
          and then (if Status = Success
                    then
                      Expansions_Needed (Nodes, Root) <= Max_Expansions
                      and then Tree_Compiled (Nodes, Root, Result)
                      and then Result.Class_Capacity
                               >= Class_Count (Nodes, Root)
                      and then Long_Long_Integer (State_Count (Result))
                               = 1 + Slots (Nodes, Root))
          and then (if Status = State_Limit
                    then
                      Slots (Nodes, Root)
                      >= Long_Long_Integer (Result.Capacity)
                      or else Result.Class_Capacity
                              < Class_Count (Nodes, Root)));

   --  Compiler correctness: a compiled program's language is its tree's.
   procedure Lemma_Compiler_Correct
     (Nodes : Tree;
      Root  : Live_Node;
      Self  : Program;
      Text  : String;
      Whole : Boolean)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (Nodes)
       and then Well_Formed (Self)
       and then Is_Valid (Self)
       and then Tree_Compiled (Nodes, Root, Self),
     Post  =>
       NFA_Accepts (Self, Text, Whole)
       = Tree_Accepts (Nodes, Root, Text, Whole)
       and then (if Whole
                 then Full_Match (Self, Text)
                 else Search (Self, Text))
                = Tree_Accepts (Nodes, Root, Text, Whole);

   --  Apply the theorem to the actual compiler for an arbitrary supplied text.
   procedure Compile_Tree_For_Text
     (Nodes  : Tree;
      Root   : Live_Node;
      Text   : String;
      Whole  : Boolean;
      Result : out Program;
      Status : out Compile_Status)
   with
     Ghost => Static,
     Pre   => Tree_Valid (Nodes),
     Post  =>
       Well_Formed (Result)
       and then (Is_Valid (Result) = (Status = Success))
       and then Status in Success | State_Limit | Expansion_Limit
       and then (if Status = Success
                 then
                   (if Whole
                    then Full_Match (Result, Text)
                    else Search (Result, Text))
                   = Tree_Accepts (Nodes, Root, Text, Whole));

private
   subtype State_Id is Natural range 0 .. Max_States;
   subtype Live_State is State_Id range 1 .. Max_States;
   --  Round each state number to a whole number of bytes, so the
   --  workspace can be indexed directly even with narrow links.
   type Link is record
      Id : State_Id := 0;
   end record
   with Pack;
   Empty_Link : constant Link := (Id => 0);
   --  Keep 16-bit links naturally aligned in the default instance.
   type Sparse_Links is array (State_Id range <>) of Link with Alignment => 2;
   type Sparse_Set (Capacity : State_Id) is record
      Dense    : Sparse_Links (1 .. Capacity) := [others => Empty_Link];
      Index    : Sparse_Links (1 .. Capacity) := [others => Empty_Link];
      Length   : State_Id := 0;
      Has_Zero : Boolean := False;
   end record;

   type Matcher (Capacity : Workspace_Capacity) is record
      --  Direct programs need neither the links nor the set headers.
      case Capacity is
         when 0 =>
            null;

         when others =>
            Current : Sparse_Set (Capacity);
      end case;
   end record;

   type Opcode is (Dead, Consume, Split, At_Start, At_End, Accept_State);
   type Instruction is record
      Op             : Opcode := Dead;
      Bytes          : Byte_Set := Empty_Bytes;
      Next_1, Next_2 : State_Id := 0;
   end record;
   type Code_Array is array (Live_State) of Instruction;
   --  For byte tests, 0 .. 255 denote literals and 256 .. 511
   --  denote their complements. The next Max_Nodes values index
   --  class masks. Higher values encode two inclusive endpoints.
   --  A split stores its second target in the same field.
   Last_Mask  : constant Long_Long_Integer :=
     511 + Long_Long_Integer (Max_Nodes);
   subtype Operand is
     Long_Long_Integer
       range 0
             .. Long_Long_Integer'Max
                  (Long_Long_Integer (Max_States),
                   Long_Long_Integer'Max (65_535, Last_Mask));
   function Mask (Key : Operand) return Node_Id
   is (if Key in 512 .. Last_Mask then Node_Id (Key - 511) else 0)
   with Inline;
   function Lower (Key : Operand) return Character
   is (Character'Val (Key mod 256))
   with Inline;
   function Upper (Key : Operand) return Character
   is (Character'Val ((Key / 256) mod 256))
   with Inline;
   function Interval (First, Last : Character) return Byte_Set
   with
     Global => null,
     Post   =>
       (Static =>
          (for all B in Character =>
             Interval'Result (B) = (B in First .. Last)));
   function Literal (Key : Operand) return Character
   is (if Key <= 255 then Character'Val (Key) else Character'First)
   with Inline;
   --  Keep the alignment independent of the scalar base type of
   --  Arg. The default instance fits 3 + 16 + 13 bits in four bytes.
   type Cell is record
      Op     : Opcode := Dead;
      Arg    : Operand := 0;
      Next_1 : Link;
   end record
   with Pack, Alignment => 1;
   function Next_2 (C : Cell) return State_Id
   is (if C.Op = Split and then C.Arg <= Long_Long_Integer (Max_States)
       then State_Id (C.Arg)
       else 0)
   with Inline;
   function Encode
     (Op : Opcode; A, B : State_Id; Key : Operand := 0) return Cell
   is ((Op     => Op,
        Next_1 => (Id => A),
        Arg    => (if Op = Split then Operand (B) else Key)))
   with Inline;
   --  GNAT can clear an array of this constant in bulk. Calling Encode
   --  in the aggregate produced a loop even for an all-zero instruction.
   Empty_Cell : constant Cell := (Op => Dead, Arg => 0, Next_1 => (Id => 0));
   type Code_Storage is array (Live_State range <>) of Cell;
   type Class_Array is array (Live_Node range <>) of Byte_Set;
   function Inline_Bytes (Key : Operand) return Byte_Set
   is (if Key <= 255
       then Single (Literal (Key))
       elsif Key <= 511
       then not Single (Lower (Key))
       elsif Key > Last_Mask
       then Interval (Lower (Key), Upper (Key))
       else Single (Character'First));
   function Members (Classes : Class_Array; Key : Operand) return Byte_Set
   is (if Mask (Key) in Classes'Range
       then Classes (Mask (Key))
       else Inline_Bytes (Key));
   function Matches_Byte
     (Classes : Class_Array; Key : Operand; C : Character) return Boolean
   is (if Key <= 255
       then C = Literal (Key)
       elsif Key <= 511
       then C /= Lower (Key)
       elsif Key > Last_Mask
       then C in Lower (Key) .. Upper (Key)
       elsif Mask (Key) in Classes'Range
       then Classes (Mask (Key)) (C)
       else C = Character'First)
   with
     Inline,
     Post => (Static => Matches_Byte'Result = Members (Classes, Key) (C));
   type State_Set is array (State_Id) of Boolean;

   type Repeat_Block is record
      Head, Tail, Atom : State_Id := 0;
      --  Optional final anchor or the accepting instruction.
      Bottom           : Natural range 0 .. 2 := 0;
   end record
   with Pack;

   type Plan_Kind is (General, Paired_Choice, Loop_Key, Initial_Run);
   --  For a leading run keep the repeated byte and a one-byte
   --  filter on its possible exits. A collision needs a closer look.
   subtype Exit_Slot is Natural range 0 .. 7;
   type Exit_Mask is array (Exit_Slot) of Boolean with Pack, Alignment => 1;
   Any_Exit : constant Exit_Mask := [others => True];
   type Search_Plan is record
      Kind    : Plan_Kind := General;
      Byte    : Character := Character'First;
      Allowed : Exit_Mask := Any_Exit;
   end record;
   function Internal_Valid (Self : Program) return Boolean
   with Ghost;
   type Program
     (Capacity       : Program_Capacity;
      Class_Capacity : Node_Id)
   is record
      Code                : Code_Storage (1 .. Capacity) :=
        [others => Empty_Cell];
      Classes             : Class_Array (1 .. Class_Capacity) :=
        [others => Empty_Bytes];
      Count, Start        : State_Id := 0;
      Valid               : Boolean := False;
      Plan                : Search_Plan;
      Final, Key, Restart : Link;
      Block               : Repeat_Block;
   end record
   with Type_Invariant => Internal_Valid (Program);
   function Links_Valid (Code : Code_Storage; Count : State_Id) return Boolean
   is (Code'First = 1
       and then Count <= Code'Last
       and then (for all Id in 1 .. Count =>
                   Code (Id).Next_1.Id <= Count
                   and Next_2 (Code (Id)) <= Count))
   with Ghost;
   function Links_Valid (Self : Program) return Boolean
   is (Links_Valid (Self.Code, Self.Count))
   with Ghost;
   function Plan_For (Self : Program) return Search_Plan
   with
     Global => null,
     Pre    =>
       (Static =>
          Links_Valid (Self) and then Self.Restart.Id in 1 .. Self.Count);
   function Mandatory_Entry (Self : Program; K : State_Id) return Boolean
   with Global => null;
   function Mandatory_Test (Self : Program; K : State_Id) return Boolean
   with Global => null;
   function Required_Final (Self : Program; K : State_Id) return Boolean
   with Global => null;
   function Valid_Block (Self : Program; R : Repeat_Block) return Boolean
   with Global => null;
   function Internal_Valid (Self : Program) return Boolean
   is (Links_Valid (Self)
       and then (if Self.Valid
                 then
                   Self.Start in 1 .. Self.Count
                   and then Self.Restart.Id in 1 .. Self.Start
                   and then Self.Plan = Plan_For (Self)
                   and then (Self.Restart.Id = Self.Start
                             or else (Self.Code (Self.Start).Op = Split
                                      and then Next_2 (Self.Code (Self.Start))
                                               = Self.Restart.Id
                                      and then Mandatory_Entry
                                                 (Self, Self.Restart.Id)))
                   and then (Self.Key.Id = 0
                             or else Mandatory_Test (Self, Self.Key.Id))
                   and then (Self.Final.Id = 0
                             or else Required_Final (Self, Self.Final.Id))
                   and then (Self.Block.Head = 0
                             or else Valid_Block (Self, Self.Block))));
   function Well_Formed (Self : Program) return Boolean
   is (Internal_Valid (Self));
end Spark_Re_Trees.Matching;
