import Repetition

/-! Fixed-width atoms need only the count and the original cursor.
The width can depend on the saved captures, as for a backreference. -/

namespace Regpat

variable {C R : Type} {a : Atom C} {s : Cursor C} {width : Nat}

def Fixed (a : Atom C) (registers : C) (width : Nat) : Prop :=
  ∀ t d, t.captures = registers → a t = some d → d = width

theorem fixed_endpoint (fixed : Fixed a s.captures width) {i : Nat}
    (ok : possible a i s) :
    endpoint a i s = s.move (i * width) := by
  induction i generalizing s with
  | zero => simp [endpoint, Cursor.move]
  | succ i ih =>
    obtain ⟨d, h, rest⟩ := ok
    have := fixed s d rfl h
    subst d
    simp only [endpoint, h]
    rw [ih (s := s.move width) fixed rest]
    simp only [Cursor.move, Nat.succ_mul, Nat.add_assoc, Nat.add_comm width (i * width)]

theorem miss_count {a : Atom C} {s : Cursor C} (miss : a s = none) (hi : Nat) :
    count a hi s = 0 := by
  cases hi <;> simp [count, miss]

/-- A loop that has checked i copies can continue on the residual budget. -/
theorem count_split {i hi : Nat} (h : i ≤ count a hi s) :
    count a hi s = i + count a (hi - i) (endpoint a i s) := by
  induction i generalizing hi s with
  | zero => simp [endpoint]
  | succ i ih =>
    cases hi with
    | zero => simp [count] at h
    | succ hi =>
      cases he : a s with
      | none => simp [count, he] at h
      | some d =>
        simp [count, he] at h
        simp only [count, he, Nat.succ_sub_succ_eq_sub, endpoint]
        have := ih (hi := hi) (s := s.move d) h
        omega

theorem count_stops (a : Atom C) (hi : Nat) (s : Cursor C) :
    count a hi s = hi ∨ a (endpoint a (count a hi s) s) = none := by
  induction hi generalizing s with
  | zero => simp [count]
  | succ hi ih =>
    cases h : a s with
    | none => simp [count, h, endpoint]
    | some d => simpa [count, endpoint, h] using ih (s.move d)

/-- Try offsets by multiplication from the original position. A successful
assertion or empty captured string needs no counting loop. -/
def stride (p : Preference) (a : Atom C) (width lo hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) : Option R :=
  if width = 0 then
    if lo ≤ hi ∧ (lo = 0 ∨ a s = some 0) then (k s).dfs else none
  else
    probe p lo (count a hi s) (fun i => (k (s.move (i * width))).dfs)

theorem stride_first (p : Preference) (fixed : Fixed a s.captures width)
    (lo hi : Nat) (k : Cursor C → Tree R) :
    stride p a width lo hi s k = (stepwise p a lo hi s k).results.head? := by
  by_cases h : lo ≤ hi
  · rw [← candidates_first]
    unfold stride
    by_cases w : width = 0
    · subst width
      cases he : a s with
      | none =>
        cases lo with
        | zero => simp [candidates, miss_count he, probe_zero, endpoint]
        | succ lo =>
          simp [candidates, miss_count he]
          symm
          rw [probe_none_iff]
          omega
      | some d =>
        have := fixed s d rfl he
        subst d
        simp [h, empty_once p he h]
    · rw [ite_eq_right w]
      apply probe_congr
      intro i _ hi'
      rw [fixed_endpoint fixed ((count_exact a hi i s).mp hi').2]
  · simp [stride, h, stepwise, Tree.results]
    have := count_bound a hi s
    intro _
    rw [probe_none_iff]
    omega

/-- Every successful step stays within the input. -/
def BoundedBy (a : Atom C) (last : Nat) : Prop :=
  ∀ s d, a s = some d → s.pos + d ≤ last

theorem endpoint_bound {last : Nat} (bounded : BoundedBy a last)
    (start : s.pos ≤ last) {i : Nat} (ok : possible a i s) :
    (endpoint a i s).pos ≤ last := by
  induction i generalizing s with
  | zero => exact start
  | succ i ih =>
    obtain ⟨d, h, rest⟩ := ok
    rw [endpoint, h]
    exact ih (s := s.move d) (bounded s d h) rest

theorem count_fits {last : Nat} (bounded : BoundedBy a last)
    (start : s.pos ≤ last) (fixed : Fixed a s.captures width) (pos : 0 < width)
    (hi : Nat) :
    count a hi s ≤ (last - s.pos) / width := by
  have ok := ((count_exact a hi _ s).mp (Nat.le_refl _)).2
  have bound := endpoint_bound bounded start ok
  rw [fixed_endpoint fixed ok] at bound
  rw [Nat.le_div_iff_mul_le pos]
  exact Nat.le_sub_of_add_le' bound

private theorem same_count {a : Atom C} {s : Cursor C} {x y : Nat}
    (xy : count a x s ≤ y) (yx : count a y s ≤ x) : count a x s = count a y s := by
  apply Nat.le_antisymm
  · rw [count_exact]
    exact ⟨xy, ((count_exact a x _ s).mp (Nat.le_refl _)).2⟩
  · rw [count_exact]
    exact ⟨yx, ((count_exact a y _ s).mp (Nat.le_refl _)).2⟩

/-- A positive-width unbounded loop can use the number of remaining
bytes as its limit. The answer is the same for every larger finite bound,
including when the lower bound itself exceeds the remaining input. -/
theorem unlimited_first {last : Nat} (p : Preference) (bounded : BoundedBy a last)
    (start : s.pos ≤ last) (fixed : Fixed a s.captures width) (pos : 0 < width)
    (lo hi : Nat) (enough : last - s.pos ≤ hi) (k : Cursor C → Tree R) :
    stride p a width lo (last - s.pos) s k =
      (stepwise p a lo hi s k).results.head? := by
  rw [← stride_first p fixed]
  have le := Nat.le_trans (count_fits bounded start fixed pos hi) (Nat.div_le_self _ _)
  have eq := same_count (Nat.le_trans (count_bound a (last - s.pos) s) enough) le
  simp only [stride, ite_eq_right (Nat.ne_of_gt pos), eq]

end Regpat
