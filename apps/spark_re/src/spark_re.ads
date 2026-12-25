--  Byte-oriented regular expressions. No allocation, I/O, or global state.
--  Instantiate to choose the storage budget; each compiled Program owns its NFA.
--
--  The parser, the counted-repeat optimization and the NFA compiler and
--  simulator are independent children of Spark_Re_Trees. They share only
--  the syntax tree and its span semantics.

with Spark_Re_Common;
use type Spark_Re_Common.Compile_Status;
with Spark_Re_Trees;
with Spark_Re_Trees.Matching;
with Spark_Re_Trees.Counted;

generic
   Max_Nodes : Positive := 512;
   Max_States : Positive := 4_096;
package Spark_Re with SPARK_Mode, Always_Terminates is
   Max_Pattern_Length : constant := Spark_Re_Common.Max_Pattern_Length;
   Max_Syntax_Nodes   : constant Positive := Max_Nodes;
   Max_Repetition     : constant := Spark_Re_Common.Max_Repetition;

   subtype Compile_Status is Spark_Re_Common.Compile_Status;
   function Success return Compile_Status renames Spark_Re_Common.Success;
   function Syntax_Error return Compile_Status
   renames Spark_Re_Common.Syntax_Error;
   function Pattern_Too_Long return Compile_Status
   renames Spark_Re_Common.Pattern_Too_Long;
   function Node_Limit return Compile_Status
   renames Spark_Re_Common.Node_Limit;
   function State_Limit return Compile_Status
   renames Spark_Re_Common.State_Limit;
   function Expansion_Limit return Compile_Status
   renames Spark_Re_Common.Expansion_Limit;

   --  A constrained object can reserve fewer instructions. Bare Program
   --  declarations retain the instance's full capacity.
   subtype Program_Capacity is Positive range 1 .. Max_States;
   --  Each mask requires a leaf. Joining L leaves needs L - 1
   --  binary nodes, even without counting repetition nodes.
   subtype Class_Limit is Natural range 0 .. (Max_Nodes - 1) / 2 + 1;
   type Program_Size is record
      States  : Program_Capacity;
      Classes : Class_Limit;
   end record;
   type Program
     (Capacity       : Program_Capacity := Max_States;
      Class_Capacity : Class_Limit := Class_Limit'Last)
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
   --  programs have a live entry point. This does not specify pattern parsing.
   function Well_Formed (Self : Program) return Boolean
   with Ghost, Global => null;
   --  Number of slots needed on success, capped at the instance limit.
   --  A parse error needs just one slot for an invalid program. This
   --  optional sizing pass parses the pattern without expanding repeats.
   function Capacity_For (Pattern : String) return Program_Size
   with Global => null;

   function Pattern_Valid (Pattern : String) return Boolean
   with Ghost => Static, Global => null;
   --  Minimum Max_Nodes for a valid pattern. This includes the root
   --  frame and all simultaneously open groups as well as the tree.
   function Parser_Requirement (Pattern : String) return Positive
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Pattern'Length <= Max_Pattern_Length and then Pattern_Valid (Pattern),
     Post   => Parser_Requirement'Result <= 2 * Pattern'Length + 1;

   --  Valid syntax and within all instance limits. A program with
   --  Capacity_For (Pattern) slots compiles exactly these patterns.
   function Compilable (Pattern : String) return Boolean
   with Ghost => Static, Global => null;
   function Compiled_From (Self : Program; Pattern : String) return Boolean
   with Ghost => Static, Global => null;

   procedure Compile
     (Pattern : String; Result : out Program; Status : out Compile_Status)
   with
     Global => null,
     Always_Terminates,
     Post   =>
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
                   = (Compilable (Pattern)
                      and then Result.Capacity >= Capacity_For (Pattern).States
                      and then Result.Class_Capacity
                               >= Capacity_For (Pattern).Classes)
          and then (if Status = Success
                    then
                      Pattern_Valid (Pattern)
                      and then Compiled_From (Result, Pattern)
                      and then State_Count (Result)
                               = Capacity_For (Pattern).States
                      and then Result.Class_Capacity
                               >= Capacity_For (Pattern).Classes)
          and then (if Status = State_Limit
                    then
                      Result.Capacity < Capacity_For (Pattern).States
                      or else Result.Class_Capacity
                              < Capacity_For (Pattern).Classes
                      or else Result.Capacity = Max_States));

   --  Declarative semantics of the length guard and NFA, with absolute anchors
   --  and restart at every text boundary for search. This does not specify
   --  which NFA Compile must construct for a given pattern.
   function NFA_Accepts
     (Self : Program; Text : String; Whole : Boolean) return Boolean
   with Ghost => Static, Global => null;
   --  Search accepts a substring; Full_Match accepts the entire byte string.
   --  Invalid programs return False. Anchors refer to the entire input string.
   function Search (Self : Program; Text : String) return Boolean
   with
     Global => null,
     Post   => (if not Is_Valid (Self) then not Search'Result);
   pragma
     Postcondition (Static => Search'Result = NFA_Accepts (Self, Text, False));
   function Full_Match (Self : Program; Text : String) return Boolean
   with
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
     Global => null,
     Pre    =>
       Work.Capacity = State_Count (Self)
       or else Work.Capacity = Workspace_Size (Self);
   pragma Precondition (Static => Matcher_Valid (Work));
   pragma
     Postcondition
       (Static =>
          Matcher_Valid (Work) and then Found = Full_Match (Self, Text));

   --  Pattern-only language semantics, independent of parsing, tree
   --  allocation, compilation, and simulation.
   function Pattern_Accepts
     (Pattern, Text : String; Whole : Boolean) return Boolean
   with Ghost => Static, Global => null;

   --  Apply the certificate from Compile to an already compiled program
   --  and any new input, without recompiling even in the proof.
   procedure Lemma_Compiled_Match
     (Self : Program; Pattern, Text : String; Whole : Boolean)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Compiled_From (Self, Pattern),
     Post   =>
       NFA_Accepts (Self, Text, Whole) = Pattern_Accepts (Pattern, Text, Whole)
       and then (if Whole
                 then Full_Match (Self, Text)
                 else Search (Self, Text))
                = Pattern_Accepts (Pattern, Text, Whole);

   --  Apply the actual compilation operation and prove its result for any
   --  supplied text. Capacity failures remain explicit.
   procedure Compile_For_Text
     (Pattern, Text : String;
      Whole         : Boolean;
      Result        : out Program;
      Status        : out Compile_Status)
   with
     Ghost => Static,
     Post  =>
       Well_Formed (Result)
       and then (Is_Valid (Result) = (Status = Success))
       and then (if Status = Success
                 then
                   NFA_Accepts (Result, Text, Whole)
                   = Pattern_Accepts (Pattern, Text, Whole)
                   and then (if Whole
                             then Full_Match (Result, Text)
                             else Search (Result, Text))
                            = Pattern_Accepts (Pattern, Text, Whole));
private
   package Trees is new Spark_Re_Trees (Max_Nodes);
   package Matching is new Trees.Matching (Max_States);
   package Counted is new Trees.Counted;

   type Program
     (Capacity       : Program_Capacity := Max_States;
      Class_Capacity : Class_Limit := Class_Limit'Last)
   is record
      Impl  : Matching.Program (Capacity, Class_Capacity);
      Guard : Counted.Limits := Counted.Unrestricted;
   end record;

   type Matcher (Capacity : Workspace_Capacity) is limited record
      Impl : Matching.Matcher (Capacity);
   end record;

   function Well_Formed (Self : Program) return Boolean
   is (Matching.Well_Formed (Self.Impl));
end Spark_Re;
