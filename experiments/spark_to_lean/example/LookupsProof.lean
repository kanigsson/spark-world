import Lookups
open Ada.Lookups

theorem lemma_read : Lemma_Read := by
  intro s i d h
  simp only [Int.ofNat_eq_natCast] at h
  simp [Read_Or, h.1, h.2]

theorem read_or_outside (s : List Bool) (i : Int) (d : Bool)
    (h : i < 1 ∨ (s.length : Int) < i) : Read_Or s i d = d := by
  unfold Read_Or
  split
  · rename_i inside
    simp at inside
    omega
  · rfl

theorem second_bit (a b d : Bool) (s : List Bool) : Read_Or (a :: b :: s) 2 d = b := by
  simp [Read_Or]
  split
  · rfl
  · omega

#print axioms lemma_read
#print axioms read_or_outside
#print axioms second_bit
