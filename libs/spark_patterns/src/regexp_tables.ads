--  A bounded cache of complete deterministic transitions. If subset
--  construction runs out of room, retain the original position program.
with Regexp_Alphabets; use Regexp_Alphabets;
with Regexp_Positions; use Regexp_Positions;
with Regexp_Syntax;    use Regexp_Syntax;

package Regexp_Tables
  with SPARK_Mode, Pure, Always_Terminates
is
   type Matrix is array (State_Id range <>, Index range <>) of Index
   with Component_Size => 8;
   type Wide_Matrix is array (State_Id range <>, Index range <>) of State_Id
   with Component_Size => 16;
   type Finals is array (State_Id range <>) of Boolean;
   type Program
     (States  : State_Id;
      Columns : Index;
      Length  : Natural;
      Wide    : Boolean)
   is record
      Map  : Mapping;
      Stop : Finals (0 .. States);
      Code : Symbols (1 .. Length);
      case Wide is
         when False =>
            Edges : Matrix (0 .. States, 0 .. Columns);

         when True =>
            Wide_Edges : Wide_Matrix (0 .. States, 0 .. Columns);
      end case;
   end record;

   function Edge (P : Program; I : State_Id; K : Index) return State_Id
   is (if P.Wide then P.Wide_Edges (I, K) else P.Edges (I, K))
   with Inline, Pre => I <= P.States and then K <= P.Columns;

   function Safe (P : Program) return Boolean
   is (P.States = 0
       or else ((for all C in Character => P.Map (C) <= P.Columns)
                and then (for all I in 0 .. P.States =>
                            (for all K in 0 .. P.Columns =>
                               Edge (P, I, K) <= P.States))
                and then not P.Stop (0)
                and then (for all K in 0 .. P.Columns => Edge (P, 0, K) = 0)))
   with Ghost => Static;

   function Compiled (P : Program; Code : Symbols) return Boolean
   with Ghost => Static, Pre => Code'First = 1;

   function Build (Code : Symbols) return Program
   with
     Pre  => Code'First = 1 and Code'Last >= 0,
     Post =>
       (Static => Safe (Build'Result) and then Compiled (Build'Result, Code));

   function Result (P : Program; Text : String) return Boolean
   with Ghost => Static, Pre => Safe (P);

   function Run (P : Program; Text : String) return Boolean
   with
     Pre  => (Static => Safe (P)),
     Post => (Static => Run'Result = Result (P, Text));

   procedure Lemma_Language (P : Program; Code : Symbols; Text : String)
   with
     Ghost => Static,
     Pre   => Safe (P) and then Code'First = 1 and then Compiled (P, Code),
     Post  => Result (P, Text) = Language (Code, Text);
end Regexp_Tables;
