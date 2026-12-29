import Histories

theorem lemma_append : Ada.Histories.Lemma_Append := by
  intro s b
  simp [Ada.Histories.Record_Bit]

#print axioms lemma_append
