import Counters
import Std.Tactic.BVDecide

theorem lemma_wrap : Ada.Counters.Lemma_Wrap := by
  intro x
  unfold Ada.Counters.Next
  bv_decide

#print axioms lemma_wrap
