--  In Verify_Budgets the engine sees two positive constants without
--  variable input. Keep the two bodies out of the spec so the proof
--  cannot use any particular node or state count.

package Proof_Budgets
  with SPARK_Mode
is
   function Nodes return Positive
   with Global => null;
   function States return Positive
   with Global => null;
end Proof_Budgets;
