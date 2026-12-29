import Cycles

theorem lemma_advance : Ada.Cycles.Lemma_Advance := by
  intro ⟨current, past⟩
  cases current <;> simp [Ada.Cycles.Advance, List.prefix_append]

#print axioms lemma_advance
