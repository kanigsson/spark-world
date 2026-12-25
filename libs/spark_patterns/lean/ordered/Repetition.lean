import Priorities

/-! A deterministic atom may inspect the captures and the current input
offset. Success returns its length, possibly zero. Only the continuation
can change the captures. The input itself is fixed in the atom. -/

namespace Regpat

structure Cursor (C : Type) where
  pos : Nat
  captures : C

variable {C R : Type}

def Cursor.move (s : Cursor C) (d : Nat) : Cursor C :=
  { s with pos := s.pos + d }

abbrev Atom (C : Type) := Cursor C → Option Nat

/-- Optional copies admit exit at each count. After a successful empty
step, only the exit remains. It can duplicate an endpoint. -/
def optional (p : Preference) (a : Atom C) : Nat → Cursor C → Tree (Cursor C)
  | 0, s => .hit s
  | n + 1, s =>
    optionalChoice p (.hit s)
      (match a s with
       | none => .fail
       | some 0 => .step (.hit s)
       | some (d + 1) => .step (optional p a n (s.move (d + 1))))

/-- First meet the lower bound. A mandatory empty step still leaves the
remaining mandatory copies to check and disables further optional ones. -/
def copies (p : Preference) (a : Atom C) : Nat → Nat → Cursor C → Tree (Cursor C)
  | 0, extra, s => optional p a extra s
  | lo + 1, extra, s =>
    match a s with
    | none => .fail
    | some 0 => .step (copies p a lo 0 s)
    | some (d + 1) => .step (copies p a lo extra (s.move (d + 1)))

def stepwise (p : Preference) (a : Atom C) (lo hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) : Tree R :=
  if lo ≤ hi then (copies p a lo (hi - lo) s).bind k else .fail

/-- Count from the original input. This is a mathematical count of
successes. The zero-width shortcut below avoids counting empty steps. -/
def count (a : Atom C) : Nat → Cursor C → Nat
  | 0, _ => 0
  | n + 1, s =>
    match a s with
    | none => 0
    | some d => count a n (s.move d) + 1

/-- Only indices through the count are queried. -/
def endpoint (a : Atom C) : Nat → Cursor C → Cursor C
  | 0, s => s
  | i + 1, s =>
    match a s with
    | none => s
    | some d => endpoint a i (s.move d)

def possible (a : Atom C) : Nat → Cursor C → Prop
  | 0, _ => True
  | i + 1, s => ∃ d, a s = some d ∧ possible a i (s.move d)

theorem count_exact (a : Atom C) (hi i : Nat) (s : Cursor C) :
    i ≤ count a hi s ↔ i ≤ hi ∧ possible a i s := by
  induction hi generalizing i s with
  | zero => cases i <;> simp [count, possible]
  | succ hi ih =>
    cases i with
    | zero => simp [possible]
    | succ i =>
      cases h : a s <;> simp [count, possible, h, ih]

theorem count_bound (a : Atom C) (hi : Nat) (s : Cursor C) : count a hi s ≤ hi :=
  ((count_exact a hi _ s).mp (Nat.le_refl _)).1

theorem endpoint_preserves (a : Atom C) (i : Nat) (s : Cursor C) :
    s.pos ≤ (endpoint a i s).pos ∧ (endpoint a i s).captures = s.captures := by
  induction i generalizing s with
  | zero => simp [endpoint]
  | succ i ih =>
    cases h : a s with
    | none => simp [endpoint, h]
    | some d =>
      simp only [endpoint, h]
      exact ⟨Nat.le_trans (Nat.le_add_right _ d) (ih (s.move d)).1, (ih (s.move d)).2⟩

def candidates (p : Preference) (a : Atom C) (lo hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) : Option R :=
  probe p lo (count a hi s) (fun i => (k (endpoint a i s)).dfs)

private theorem stationary {a : Atom C} {s : Cursor C} (empty : a s = some 0) (n : Nat) :
    count a n s = n ∧ endpoint a n s = s := by
  induction n with
  | zero => exact ⟨rfl, rfl⟩
  | succ n ih =>
    have same : s.move 0 = s := rfl
    simp [count, endpoint, empty, same, ih]

theorem empty_once (p : Preference) {a : Atom C} {s : Cursor C}
    (empty : a s = some 0) {lo hi : Nat} (valid : lo ≤ hi) (k : Cursor C → Tree R) :
    candidates p a lo hi s k = (k s).dfs := by
  unfold candidates
  rw [(stationary empty hi).1]
  exact (probe_congr p lo hi _ (fun _ => (k s).dfs)
    (fun i _ _ => by rw [(stationary empty i).2])).trans (probe_const p valid _)

private theorem optional_first (p : Preference) (a : Atom C) (hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) :
    ((optional p a hi s).bind k).dfs = candidates p a 0 hi s k := by
  induction hi generalizing s with
  | zero => simp [optional, Tree.bind, candidates, count, probe_zero, endpoint]
  | succ hi ih =>
    cases h : a s with
    | none =>
      cases p <;> simp [optional, optionalChoice, Tree.bind, Tree.dfs, h, candidates,
                        count, probe_zero, endpoint, Option.orElse_eq_or]
    | some d =>
      cases d with
      | zero =>
        rw [empty_once p h (Nat.zero_le _) k]
        cases p <;> simp [optional, optionalChoice, Tree.bind, Tree.dfs, h,
                          Option.orElse_eq_or]
      | succ d =>
        unfold candidates at *
        cases p <;>
          simp only [optional, optionalChoice, Tree.bind, Tree.dfs, h, count, probe_optional,
                     endpoint, Option.orElse_eq_or, ih]

private theorem copies_first (p : Preference) (a : Atom C) (lo extra : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) :
    ((copies p a lo extra s).bind k).dfs = candidates p a lo (lo + extra) s k := by
  induction lo generalizing extra s with
  | zero => simpa [copies] using optional_first p a extra s k
  | succ lo ih =>
    rw [Nat.succ_add]
    cases h : a s with
    | none =>
      symm
      simp [copies, h, Tree.bind, Tree.dfs, candidates, count, probe_none_iff]
      omega
    | some d =>
      cases d with
      | zero =>
        rw [empty_once p h (by omega) k]
        simp only [copies, h, Tree.bind, Tree.dfs, ih]
        exact empty_once p h (by omega) k
      | succ d =>
        simp only [copies, h, Tree.bind, Tree.dfs, ih, candidates, count, probe_succ, endpoint]

/-- The suffix receives each endpoint in preference order. Immediately
try the suffix once on an empty step, including for a positive minimum. -/
def atomic (p : Preference) (a : Atom C) (lo hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) : Option R :=
  if lo ≤ hi then
    if 0 < hi ∧ a s = some 0 then (k s).dfs else candidates p a lo hi s k
  else none

theorem atomic_first (p : Preference) (a : Atom C) (lo hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) :
    atomic p a lo hi s k = (stepwise p a lo hi s k).results.head? := by
  rw [← Tree.dfs_first]
  unfold atomic stepwise
  by_cases h : lo ≤ hi
  · rw [ite_eq_left h, ite_eq_left h, copies_first, Nat.add_sub_of_le h]
    split
    · next empty => exact (empty_once p empty.2 h k).symm
    · rfl
  · simp [h, Tree.dfs]

theorem candidates_first (p : Preference) (a : Atom C) (lo hi : Nat)
    (s : Cursor C) (k : Cursor C → Tree R) :
    candidates p a lo hi s k = (stepwise p a lo hi s k).results.head? := by
  rw [← atomic_first]
  unfold atomic
  split
  · next valid =>
    split
    · next empty => exact empty_once p empty.2 valid k
    · rfl
  · unfold candidates
    rw [probe_none_iff]
    have := count_bound a hi s
    omega

/-- Even a successful probe can never report a path that has taken more
than the original upper bound. Its complete suffix result is preserved. -/
theorem atomic_priority {p : Preference} {a : Atom C} {lo hi : Nat}
    {s : Cursor C} {k : Cursor C → Tree R} {r : R}
    (success : atomic p a lo hi s k = some r) :
    ∃ i, lo ≤ i ∧ i ≤ hi ∧ possible a i s ∧ (k (endpoint a i s)).dfs = some r ∧
      ∀ j, lo ≤ j → j ≤ hi → possible a j s → precedes p j i →
        (k (endpoint a j s)).dfs = none := by
  rw [atomic_first, ← candidates_first, candidates] at success
  obtain ⟨i, lo', upper, hit, miss⟩ := probe_priority success
  obtain ⟨hi', path⟩ := (count_exact a hi i s).mp upper
  exact ⟨i, lo', hi', path, hit, fun j lj hj ok =>
    miss j lj ((count_exact a hi j s).mpr ⟨hj, ok⟩)⟩

/-- Changing priority alone cannot create or destroy every successful path. -/
theorem same_failure (a : Atom C) (lo hi : Nat) (s : Cursor C) (k : Cursor C → Tree R) :
    atomic .lazy a lo hi s k = none ↔ atomic .greedy a lo hi s k = none := by
  simp only [atomic_first, ← candidates_first, candidates, probe_none_iff]

end Regpat
