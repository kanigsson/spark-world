import Search

namespace Regpat

variable {S R : Type}

inductive Preference where
  | lazy
  | greedy

/-- At an optional iteration the alternatives are exit and take another step. -/
def optionalChoice (p : Preference) (exit more : Tree S) : Tree S :=
  match p with
  | .lazy => .choice exit more
  | .greedy => .choice more exit

/-- Both limits are absolute counts from the original entry point. -/
def indices (p : Preference) (lo count : Nat) : List Nat :=
  let forward := List.range' lo (count + 1 - lo)
  match p with
  | .lazy => forward
  | .greedy => forward.reverse

theorem mem_indices {p : Preference} {lo count i : Nat} :
    i ∈ indices p lo count ↔ lo ≤ i ∧ i ≤ count := by
  cases p <;> simp only [indices, List.mem_reverse, List.mem_range'_1] <;> omega

def probe (p : Preference) (lo count : Nat) (f : Nat → Option R) : Option R :=
  (indices p lo count).findSome? f

theorem probe_none_iff (p : Preference) (lo count : Nat) (f : Nat → Option R) :
    probe p lo count f = none ↔ ∀ i, lo ≤ i → i ≤ count → f i = none := by
  simp only [probe, List.findSome?_eq_none_iff, mem_indices, and_imp]

theorem probe_congr (p : Preference) (lo count : Nat) (f g : Nat → Option R)
    (agree : ∀ i, lo ≤ i → i ≤ count → f i = g i) :
    probe p lo count f = probe p lo count g := by
  have h : ∀ i ∈ indices p lo count, f i = g i :=
    fun i hi => agree i (mem_indices.mp hi).1 (mem_indices.mp hi).2
  unfold probe
  generalize indices p lo count = xs at h ⊢
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    rw [List.findSome?_cons, List.findSome?_cons, h x (by simp),
        ih (fun i hi => h i (by simp [hi]))]

theorem probe_const (p : Preference) {lo count : Nat} (h : lo ≤ count) (r : Option R) :
    probe p lo count (fun _ => r) = r := by
  have hm : lo ∈ indices p lo count := mem_indices.mpr ⟨Nat.le_refl _, h⟩
  unfold probe
  generalize indices p lo count = xs at hm ⊢
  cases xs with
  | nil => simp at hm
  | cons x xs =>
    cases r with
    | some => rfl
    | none => simp [List.findSome?_eq_none_iff]

/-- Peel one mandatory step off the prefix of every eligible endpoint. -/
theorem probe_succ (p : Preference) (lo count : Nat) (f : Nat → Option R) :
    probe p (lo + 1) (count + 1) f = probe p lo count (fun i => f (i + 1)) := by
  have shift : indices p (lo + 1) (count + 1) = (indices p lo count).map (1 + ·) := by
    cases p <;> simp only [indices, Nat.succ_sub_succ_eq_sub,
      List.map_reverse, List.map_add_range', Nat.add_comm 1 lo]
  rw [probe, shift, List.findSome?_map]
  exact probe_congr p lo count _ _ (fun i _ _ => by simp [Nat.add_comm])

theorem probe_zero (p : Preference) (f : Nat → Option R) : probe p 0 0 f = f 0 := by
  cases p <;> simp [probe, indices, List.range'_succ]

private theorem probe_cons (x : Nat) (xs : List Nat) (f : Nat → Option R) :
    (x :: xs).findSome? f = (f x).or (xs.findSome? f) := by
  rw [List.findSome?_cons]
  cases f x <;> rfl

/-- The exit at count zero goes first for lazy and last for greedy. -/
theorem probe_optional (p : Preference) (count : Nat) (f : Nat → Option R) :
    probe p 0 (count + 1) f =
      match p with
      | .lazy => (f 0).or (probe p 0 count (fun i => f (i + 1)))
      | .greedy => (probe p 0 count (fun i => f (i + 1))).or (f 0) := by
  rw [← probe_succ p 0 count f]
  cases p with
  | lazy => simp only [probe, indices, Nat.sub_zero, Nat.succ_sub_succ_eq_sub,
                        List.range'_succ, probe_cons]
  | greedy =>
    simp only [probe, indices, Nat.sub_zero, Nat.succ_sub_succ_eq_sub,
               List.range'_succ, List.reverse_cons, List.findSome?_append,
               List.findSome?_singleton]

def precedes : Preference → Nat → Nat → Prop
  | .lazy => (· < ·)
  | .greedy => (· > ·)

theorem indices_ordered (p : Preference) (lo count : Nat) :
    (indices p lo count).Pairwise (precedes p) := by
  cases p with
  | lazy => exact List.pairwise_lt_range' 1
  | greedy => exact List.pairwise_reverse.mpr (List.pairwise_lt_range' 1)

/-- The selected endpoint succeeds. Every legal, higher-priority
endpoint failed, even when several counts can lead to the same result. -/
theorem probe_priority {p : Preference} {lo count : Nat} {f : Nat → Option R} {r : R}
    (success : probe p lo count f = some r) :
    ∃ i, lo ≤ i ∧ i ≤ count ∧ f i = some r ∧
      ∀ j, lo ≤ j → j ≤ count → precedes p j i → f j = none := by
  obtain ⟨before, i, after, eq, hit, miss⟩ := List.findSome?_eq_some_iff.mp success
  have member : i ∈ indices p lo count := by rw [eq]; simp
  obtain ⟨loi, ihi⟩ := mem_indices.mp member
  refine ⟨i, loi, ihi, hit, ?_⟩
  intro j loj jhi earlier
  have inList : j ∈ indices p lo count := mem_indices.mpr ⟨loj, jhi⟩
  have sorted := indices_ordered p lo count
  rw [eq] at inList sorted
  rcases List.mem_append.mp inList with h | h
  · exact miss j h
  · rcases List.mem_cons.mp h with same | later
    · subst j
      cases p <;> simp [precedes] at earlier
    · have rev := (List.pairwise_cons.mp
        (List.pairwise_append.mp sorted).2.1).1 j later
      cases p <;> simp only [precedes] at earlier rev <;> omega

end Regpat
