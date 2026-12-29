import Signals

theorem lemma_disabled : Ada.Signals.Lemma_Disabled := by
  intro s request disabled
  simp [Ada.Signals.Display, disabled]

#print axioms lemma_disabled
