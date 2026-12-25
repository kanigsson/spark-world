package body Spark_Regpat.Semantics
  with SPARK_Mode
is
   function Same_Captures (L, R : Registers) return Boolean
   is (L'First = R'First and L'Last = R'Last and L = R)
   with Annotate => (GNATprove, Logical_Equal);

   function Same (L, R : Verdict) return Boolean
   is (L.Found = R.Found
       and L.Last = R.Last
       and Same_Captures (L.Captures, R.Captures));

   function Agrees (E, Actual : Edges) return Boolean
   is (E.Kind = Actual.Kind
       and then (if E.Kind in Single | Fork then E.First = Actual.First)
       and then (if E.Kind = Fork then E.Second = Actual.Second));

   procedure Lemma_Node
     (P : Pattern_Matcher; Data : String; W : Span; S : State; E : Edges)
   is
      Actual : constant Edges := Expand (P, Data, W, S);
   begin
      case S.Here.Kind is
         when Branch | Group | Probe =>
            pragma Assert (Agrees (E, Actual));

         when Chain                  =>
            if S.Here.PC >= S.Here.Stop then
               pragma
                 Assert (Finish_Rule (W, S, E) and Finish_Rule (W, S, Actual));
            end if;
            pragma Assert (Agrees (E, Actual));
      end case;
      pragma Assert (Legal (S, W, E));
   end Lemma_Node;

   procedure Associate (A, B, C : Verdict) is
   begin
      null;
   end Associate;
end Spark_Regpat.Semantics;
