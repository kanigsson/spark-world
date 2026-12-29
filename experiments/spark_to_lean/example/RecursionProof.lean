import Recursion

open Ada.Recursion

theorem any_set_prefix (s : List Bool) (n : Nat) (h : n ≤ s.length) :
    Any_Set s n = true ↔ true ∈ s.take n := by
  induction n with
  | zero => rw [Any_Set]; simp
  | succ k ih =>
    have hk : k < s.length := h
    rw [Any_Set, dite_eq_left (by simp; omega)]
    change (if s[((↑(k + 1 : Nat) : Int) - 1).toNat]'(by omega) then true
            else Any_Set s (↑(k + 1 : Nat) - 1)) = true ↔ _
    simp [ih (by omega)]
    rw [List.take_succ_eq_append_getElem hk, List.mem_append, List.mem_singleton]
    exact or_comm.trans (or_congr_right eq_comm)

theorem any_set_outside (s : List Bool) (n : Int) (h : n < 0 ∨ (s.length : Int) < n) :
    Any_Set s n = false := by
  rw [Any_Set, dite_eq_right (by simp; omega)]

theorem remaining_eq (x : Byte) : Remaining x = 255 - (x.toNat : Int) := by
  induction x using Remaining.induct <;> rw [Remaining] <;> grind

#print axioms any_set_prefix
#print axioms any_set_outside
#print axioms remaining_eq
