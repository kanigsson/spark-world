import Indices
open Ada.Indices

theorem lemma_clear : Lemma_Clear := by
  intro s h
  simpa [Any_Set] using h

theorem any_set_iff (s : List Bool) : Any_Set s = true ↔ true ∈ s := by
  simp only [Any_Set, decide_eq_true_eq, List.mem_iff_get]
  apply exists_congr
  intro i
  change s[((i.val : Int) + 1 - 1).toNat]'(by omega) = true ↔ s.get i = true
  simp

#print axioms lemma_clear
#print axioms any_set_iff
