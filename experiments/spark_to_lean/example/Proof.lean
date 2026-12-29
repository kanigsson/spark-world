import Generated

theorem lemma_open : Ada.Switches.Lemma_Open := by
  intro ready blocked input h
  simp [Ada.Switches.Output, Ada.Gates.Choose, h.1, h.2]

#print axioms lemma_open
