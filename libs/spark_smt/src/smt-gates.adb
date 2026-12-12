package body SMT.Gates
  with SPARK_Mode
is
   function Encode (Op : Operator; A, B, C, Output : Literal) return Definition
   is (case Op is
         when Conjunction  =>
           ([-Output, A, -Output, B, Output, -A, -B, others => 1],
            [2, 4, 7, 0],
            3),
         when Disjunction  =>
           ([Output, -A, Output, -B, -Output, A, B, others => 1],
            [2, 4, 7, 0],
            3),
         when Exclusive_Or =>
           ([-A, -B, -Output, A, B, -Output, A, -B, Output, -A, B, Output],
            [3, 6, 9, 12],
            4),
         when Conditional  =>
           ([-A, -B, Output, -A, B, -Output, A, -C, Output, A, C, -Output],
            [3, 6, 9, 12],
            4));

   procedure Equivalence
     (Op : Operator; A, B, C, Output : Literal; M : Assignment) is
   begin
      case Op is
         when Conjunction  =>
            null;

         when Disjunction  =>
            null;

         when Exclusive_Or =>
            null;

         when Conditional  =>
            null;
      end case;
   end Equivalence;
end SMT.Gates;
