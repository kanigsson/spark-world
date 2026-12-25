with Spark_Regpat.Rules;
with Pattern_Bytes;
with Regpat_Syntax;          use Regpat_Syntax;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;
with Spark_Regpat.Paths;     use Spark_Regpat.Paths;

private package Spark_Regpat.Guards
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   type Kind is (Unrestricted, Required, Letters);
   type Filter (Mode : Kind := Unrestricted) is record
      case Mode is
         when Unrestricted =>
            null;

         when Required =>
            PC : Address := 0;
            H  : Instruction;

         when Letters =>
            Set : Pattern_Bytes.Byte_Set;
      end case;
   end record;

   function Possible
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural; F : Filter)
      return Boolean
   is (case F.Mode is
         when Unrestricted => True,
         when Required     => Accepts (P, (F.PC, F.H, None), Data, W, Base),
         when Letters      =>
           Base < W.Hi
           and then Pattern_Bytes.Contains
                      (F.Set, Pattern_Bytes.Byte (Data, Base)))
   with Pre => Within (Data, W, Base), Inline;

   --  For alternatives, restrict the starting byte only if every
   --  branch constrains it. Nesting limits speculative analysis only.
   --  Keep Inspect and Leading out of line. The recursive filter
   --  analysis needs more stack than a typical successful search.
   Look_Through : constant := 2;
   function Inspect
     (P        : Pattern_Matcher;
      PC, Stop : Address;
      K        : Form;
      Depth    : Natural := Look_Through) return Filter
   with Subprogram_Variant => (Decreases => Depth);
   pragma No_Inline (Inspect);
   procedure Reject_At
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      S     : State;
      Depth : Natural := Look_Through)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Depth),
     Pre                =>
       Valid (Data, W, S)
       and then S.Here.Kind in Chain | Branch
       and then not Possible
                      (P,
                       Data,
                       W,
                       S.Here.Pos,
                       Inspect
                         (P, S.Here.PC, S.Here.Stop, S.Here.Kind, Depth)),
     Post               => Same (Solve (P, Data, W, S), Miss);

   function Prepare (P : Pattern_Matcher) return Filter
   is (Inspect (P, 0, P.Used, Branch))
   with Inline;
   function Leading (P : Pattern_Matcher; One_Branch : Boolean) return Filter
   with
     Pre  => (Static => One_Branch = (Rules.Cut (P, 0, P.Used) = P.Used)),
     Post => (Static => Leading'Result = Prepare (P));
   pragma No_Inline (Leading);
end Spark_Regpat.Guards;
