import Offsets

theorem lemma_distance : Ada.Offsets.Lemma_Distance := by
  intro x y d order
  unfold Ada.Offsets.Shift
  omega

#print axioms lemma_distance
