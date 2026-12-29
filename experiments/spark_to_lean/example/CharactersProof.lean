import Characters

open Ada.Characters

theorem lemma_read_character : Lemma_Read := by
  intro s offset default h
  unfold Read_Or Next
  rw [dite_eq_left (by simp at *; omega)]
  rfl

#print axioms lemma_read_character
