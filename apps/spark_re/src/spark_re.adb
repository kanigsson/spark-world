with Spark_Re_Trees.Parsing;
with Spark_Re_Trees.Coalescing;

package body Spark_Re
  with SPARK_Mode
is
   package Parsing is new Trees.Parsing;
   package Coalescing is new Trees.Coalescing;
   use Trees;
   use type Counted.Limits;

   function Is_Valid (Self : Program) return Boolean
   is (Matching.Is_Valid (Self.Impl));
   function State_Count (Self : Program) return Natural
   is (Matching.State_Count (Self.Impl));

   function NFA_Accepts
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   is (Counted.Allows (Self.Guard, Text, Whole)
       and then Matching.NFA_Accepts (Self.Impl, Text, Whole));

   function Search (Self : Program; Text : String) return Boolean
   is (Counted.Allows (Self.Guard, Text, False)
       and then Matching.Search (Self.Impl, Text));
   function Full_Match (Self : Program; Text : String) return Boolean
   is (Counted.Allows (Self.Guard, Text, True)
       and then Matching.Full_Match (Self.Impl, Text));

   function Workspace_Size (Self : Program) return Workspace_Capacity
   is (Matching.Workspace_Size (Self.Impl));

   function Matcher_Valid (Work : Matcher) return Boolean
   is (Matching.Matcher_Valid (Work.Impl));

   procedure Initialize (Work : out Matcher) is
   begin
      Matching.Initialize (Work.Impl);
   end Initialize;

   procedure Search_With
     (Self  : Program;
      Text  : String;
      Work  : in out Matcher;
      Found : out Boolean) is
   begin
      if Counted.Allows (Self.Guard, Text, False) then
         Matching.Search_With (Self.Impl, Text, Work.Impl, Found);
      else
         Found := False;
      end if;
   end Search_With;

   procedure Full_Match_With
     (Self  : Program;
      Text  : String;
      Work  : in out Matcher;
      Found : out Boolean) is
   begin
      if Counted.Allows (Self.Guard, Text, True) then
         Matching.Full_Match_With (Self.Impl, Text, Work.Impl, Found);
      else
         Found := False;
      end if;
   end Full_Match_With;

   function Pattern_Accepts
     (Pattern, Text : String; Whole : Boolean) return Boolean
   is (Parsing.Pattern_Accepts (Pattern, Text, Whole));

   function Pattern_Valid (Pattern : String) return Boolean
   is (Parsing.Pattern_Valid (Pattern));

   function Parser_Requirement (Pattern : String) return Positive
   is (Parsing.Parser_Requirement (Pattern));

   --  A pure parse gives the sizing pass, the compiler and the ghost
   --  certificate the same tree without saving it in the compiled object.
   type Parsed
     (Capacity : Live_Node;
      Masks    : Node_Id)
   is limited record
      Nodes  : Tree (Capacity, Masks);
      How    : Counted.Change;
      Pair   : Coalescing.Change;
      Root   : Node_Id;
      Status : Compile_Status;
   end record;

   function Size_Of (P : Parsed) return Program_Size
   is (if P.Status /= Success
       then (1, 0)
       else
         (Program_Capacity
            (Long_Long_Integer'Min
               (Long_Long_Integer (Max_States),
                1 + Matching.Slots (P.Nodes, P.Root))),
          Matching.Class_Count (P.Nodes, P.Root)))
   with
     Pre =>
       (Static =>
          Tree_Valid (P.Nodes)
          and then (if P.Status = Success
                    then
                      P.Root /= 0
                      and then Byte_Nodes (P.Nodes, P.Root)
                               <= Class_Limit'Last));

   function Within_Limits (P : Parsed) return Boolean
   is (P.Status = Success
       and then Matching.Slots (P.Nodes, P.Root)
                < Long_Long_Integer (Max_States)
       and then Matching.Expansions_Needed (P.Nodes, P.Root)
                <= Matching.Max_Expansions)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (P.Nodes) and then (if P.Status = Success then P.Root /= 0);

   function Represents (Self : Program; P : Parsed) return Boolean
   is (P.Status = Success
       and then Is_Valid (Self)
       and then Well_Formed (Self)
       and then Counted.Valid (P.Nodes, P.Root, P.How)
       and then Self.Guard = Counted.Bounds (P.How)
       and then Matching.Tree_Compiled (P.Nodes, P.Root, Self.Impl))
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (P.Nodes) and then (if P.Status = Success then P.Root /= 0);

   --  Both simplifications preserve the entire class table when
   --  reversed. The grammar uses equality of individual byte sets.
   procedure Lemma_Same_Nodes (A, Middle, B : Tree; Limit : Live_Node)
   with
     Ghost => Static,
     Pre   => Coalescing.Same (Middle, A) and then Coalescing.Same (Middle, B),
     Post  => (for all I in 1 .. Limit => Same_Node (A, B, I))
   is
      use type Spark_Re_Common.Byte_Set;
   begin
      for I in 1 .. Limit loop
         pragma Assert (Get (Middle, I) = Get (A, I));
         pragma Assert (Get (Middle, I) = Get (B, I));
         pragma Assert (Get (A, I) = Get (B, I));
         pragma
           Assert (Class_Bytes (A, Get (A, I)) = Class_Bytes (B, Get (B, I)));
         pragma Loop_Invariant (for all J in 1 .. I => Same_Node (A, B, J));
      end loop;
   end Lemma_Same_Nodes;

   --  A constrained result is built on the caller's stack. An
   --  unconstrained function result could allocate on the secondary stack.
   generic
      Limit : Live_Node;
   package Parser with Always_Terminates is
      subtype Buffer is Parsed (Limit, Mask_Space (Limit));
      function Parse (Pattern : String) return Buffer
      with
        Global => null,
        Pre    => (Static => Parsing.Node_Budget (Pattern) <= Limit),
        Post   =>
          (Static =>
             Tree_Valid (Parse'Result.Nodes)
             and then Parse'Result.Status
                      in Success | Syntax_Error | Node_Limit | Pattern_Too_Long
             and then (Parse'Result.Status = Pattern_Too_Long)
                      = (Pattern'Length > Max_Pattern_Length)
             and then (if Parse'Result.Status = Node_Limit
                       then Pattern'Length >= Max_Nodes / 2)
             and then (if Pattern_Valid (Pattern)
                       then Parse'Result.Status /= Syntax_Error)
             and then (if Pattern'Length <= Max_Pattern_Length
                         and then Pattern_Valid (Pattern)
                       then
                         (Parse'Result.Status = Node_Limit)
                         = (Parser_Requirement (Pattern) > Max_Nodes))
             and then (if Parse'Result.Status = Success
                       then
                         Parse'Result.Root /= 0
                         and then Byte_Nodes
                                    (Parse'Result.Nodes, Parse'Result.Root)
                                  <= Class_Limit'Last
                         and then Pattern_Valid (Pattern)
                         and then Counted.Valid
                                    (Parse'Result.Nodes,
                                     Parse'Result.Root,
                                     Parse'Result.How)
                         and then Coalescing.Valid
                                    (Counted.Original
                                       (Parse'Result.Nodes, Parse'Result.How),
                                     Parse'Result.Root,
                                     Parse'Result.Pair)
                         and then Parsing.Grammar
                                    (Pattern,
                                     Coalescing.Original
                                       (Counted.Original
                                          (Parse'Result.Nodes,
                                           Parse'Result.How),
                                        Parse'Result.Pair),
                                     Parse'Result.Root,
                                     0,
                                     Pattern'Length,
                                     Parsing.Expr_Grammar)));

      function Size (Pattern : String) return Program_Size
      with
        No_Inline,
        Pre  => (Static => Parsing.Node_Budget (Pattern) <= Limit),
        Post => (Static => Size'Result = Size_Of (Parse (Pattern)));

      procedure Build
        (Pattern : String; Result : out Program; Status : out Compile_Status)
      with
        No_Inline,
        Pre  => (Static => Parsing.Node_Budget (Pattern) <= Limit),
        Post =>
          (Is_Valid (Result) = (Status = Success)) and Well_Formed (Result);
      pragma
        Postcondition
          (Static =>
             Result.Capacity = Result.Capacity'Old
             and then Result.Class_Capacity = Result.Class_Capacity'Old
             and then (if Pattern_Valid (Pattern) then Status /= Syntax_Error)
             and then (Status = Pattern_Too_Long)
                      = (Pattern'Length > Max_Pattern_Length)
             and then (if Status = Node_Limit
                       then Pattern'Length >= Max_Nodes / 2)
             and then (if Pattern'Length <= Max_Pattern_Length
                         and then Pattern_Valid (Pattern)
                       then
                         (Status = Node_Limit)
                         = (Parser_Requirement (Pattern) > Max_Nodes))
             and then (Status = Success)
                      = (Within_Limits (Parse (Pattern))
                         and then Result.Capacity
                                  >= Size_Of (Parse (Pattern)).States
                         and then Result.Class_Capacity
                                  >= Size_Of (Parse (Pattern)).Classes)
             and then (if Status = Success
                       then
                         Pattern_Valid (Pattern)
                         and then Represents (Result, Parse (Pattern))
                         and then State_Count (Result)
                                  = Size_Of (Parse (Pattern)).States
                         and then Result.Class_Capacity
                                  >= Size_Of (Parse (Pattern)).Classes)
             and then (if Status = State_Limit
                       then
                         Result.Capacity < Size_Of (Parse (Pattern)).States
                         or else Result.Class_Capacity
                                 < Size_Of (Parse (Pattern)).Classes
                         or else Result.Capacity = Max_States));
   end Parser;

   package body Parser is
      function Parse (Pattern : String) return Buffer is
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Same_Node);
      begin
         return P : Buffer do
            Parsing.Parse (Pattern, P.Nodes, P.Root, P.Status);
            if P.Status = Success then
               declare
                  Before : constant Tree := P.Nodes
                  with Ghost => Static;
               begin
                  Parsing.Lemma_Grammar_Valid (Pattern, Before, P.Root);
                  Coalescing.Combine (P.Nodes, P.Root, P.Pair);
                  declare
                     Joined : constant Tree := P.Nodes
                     with Ghost => Static;
                  begin
                     Counted.Simplify (P.Nodes, P.Root, P.How);
                     Coalescing.Lemma_Change_Frame
                       (Joined,
                        Counted.Original (P.Nodes, P.How),
                        P.Root,
                        P.Pair);
                     Lemma_Same_Nodes
                       (Before,
                        Coalescing.Original (Joined, P.Pair),
                        Coalescing.Original
                          (Counted.Original (P.Nodes, P.How), P.Pair),
                        P.Root);
                  end;
                  Parsing.Lemma_Grammar_Frame
                    (Pattern,
                     Before,
                     Coalescing.Original
                       (Counted.Original (P.Nodes, P.How), P.Pair),
                     P.Root,
                     P.Root,
                     0,
                     Pattern'Length,
                     Parsing.Expr_Grammar);
               end;
            end if;
         end return;
      end Parse;

      function Size (Pattern : String) return Program_Size is
         P : constant Buffer := Parse (Pattern);
      begin
         return Size_Of (P);
      end Size;

      procedure Build
        (Pattern : String; Result : out Program; Status : out Compile_Status)
      is
         P : constant Buffer := Parse (Pattern);
      begin
         if P.Status = Success then
            Result.Guard := Counted.Bounds (P.How);
            Matching.Compile_Tree (P.Nodes, P.Root, Result.Impl, Status);
            pragma
              Assert
                (Static =>
                   (if Status = Success
                    then
                      1 + Matching.Slots (P.Nodes, P.Root)
                      <= Long_Long_Integer (Max_States)));
            pragma
              Assert
                (Static =>
                   (if Status = Success
                    then State_Count (Result) = Size_Of (P).States));
            pragma
              Assert
                (Static =>
                   (if Status = State_Limit and then Within_Limits (P)
                    then
                      Result.Capacity < Size_Of (P).States
                      or else Result.Class_Capacity < Size_Of (P).Classes));
         else
            Result.Guard := Counted.Unrestricted;
            Matching.Invalidate (Result.Impl);
            Status := P.Status;
         end if;
      end Build;

   end Parser;

   --  Pick one stack buffer for both the sizing pass and compilation.
   --  The common small cases need only a few dozen nodes. Increasing
   --  the buffer in stages avoids a jump to the full budget.
   type Buffer_Size is
     (Up_To_16, Up_To_32, Up_To_64, Up_To_128, Up_To_256, Full);
   function Limit (Size : Buffer_Size) return Live_Node
   is (Natural'Min
         (Max_Nodes,
          (case Size is
             when Up_To_16  => 16,
             when Up_To_32  => 32,
             when Up_To_64  => 64,
             when Up_To_128 => 128,
             when Up_To_256 => 256,
             when Full      => Max_Nodes)));
   function Choose (Pattern : String) return Buffer_Size
   is (if Parsing.Node_Budget (Pattern) <= Limit (Up_To_16)
       then Up_To_16
       elsif Parsing.Node_Budget (Pattern) <= Limit (Up_To_32)
       then Up_To_32
       elsif Parsing.Node_Budget (Pattern) <= Limit (Up_To_64)
       then Up_To_64
       elsif Parsing.Node_Budget (Pattern) <= Limit (Up_To_128)
       then Up_To_128
       elsif Parsing.Node_Budget (Pattern) <= Limit (Up_To_256)
       then Up_To_256
       else Full)
   with Inline;

   package Parser_16 is new Parser (Limit (Up_To_16));
   package Parser_32 is new Parser (Limit (Up_To_32));
   package Parser_64 is new Parser (Limit (Up_To_64));
   package Parser_128 is new Parser (Limit (Up_To_128));
   package Parser_256 is new Parser (Limit (Up_To_256));
   package Full_Parser is new Parser (Limit (Full));

   function Capacity_For (Pattern : String) return Program_Size
   is (case Choose (Pattern) is
         when Up_To_16  => Parser_16.Size (Pattern),
         when Up_To_32  => Parser_32.Size (Pattern),
         when Up_To_64  => Parser_64.Size (Pattern),
         when Up_To_128 => Parser_128.Size (Pattern),
         when Up_To_256 => Parser_256.Size (Pattern),
         when Full      => Full_Parser.Size (Pattern));

   function Parse (Pattern : String) return Parsed
   is (case Choose (Pattern) is
         when Up_To_16  => Parser_16.Parse (Pattern),
         when Up_To_32  => Parser_32.Parse (Pattern),
         when Up_To_64  => Parser_64.Parse (Pattern),
         when Up_To_128 => Parser_128.Parse (Pattern),
         when Up_To_256 => Parser_256.Parse (Pattern),
         when Full      => Full_Parser.Parse (Pattern))
   with Ghost => Static;

   function Compilable (Pattern : String) return Boolean
   is (Within_Limits (Parse (Pattern)));

   function Compiled_From (Self : Program; Pattern : String) return Boolean
   is (Represents (Self, Parse (Pattern)));

   procedure Compile
     (Pattern : String; Result : out Program; Status : out Compile_Status) is
   begin
      case Choose (Pattern) is
         when Up_To_16  =>
            Parser_16.Build (Pattern, Result, Status);

         when Up_To_32  =>
            Parser_32.Build (Pattern, Result, Status);

         when Up_To_64  =>
            Parser_64.Build (Pattern, Result, Status);

         when Up_To_128 =>
            Parser_128.Build (Pattern, Result, Status);

         when Up_To_256 =>
            Parser_256.Build (Pattern, Result, Status);

         when Full      =>
            Full_Parser.Build (Pattern, Result, Status);
      end case;
   end Compile;

   procedure Lemma_Compiled_Match
     (Self : Program; Pattern, Text : String; Whole : Boolean)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Matches);
      P : constant Parsed := Parse (Pattern);
   begin
      Matching.Lemma_Compiler_Correct
        (P.Nodes, P.Root, Self.Impl, Text, Whole);
      Counted.Lemma_Equivalent (P.Nodes, P.Root, P.How, Text, Whole);
      Coalescing.Lemma_Equivalent
        (Counted.Original (P.Nodes, P.How), P.Root, P.Pair, Text, Whole);
      Parsing.Lemma_Grammar_Accepts
        (Pattern,
         Text,
         Coalescing.Original (Counted.Original (P.Nodes, P.How), P.Pair),
         P.Root,
         Whole);
   end Lemma_Compiled_Match;

   procedure Compile_For_Text
     (Pattern, Text : String;
      Whole         : Boolean;
      Result        : out Program;
      Status        : out Compile_Status) is
   begin
      Compile (Pattern, Result, Status);
      if Status = Success then
         Lemma_Compiled_Match (Result, Pattern, Text, Whole);
      end if;
   end Compile_For_Text;
end Spark_Re;
