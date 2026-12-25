import Machine

/-! Refine atom endpoints and the group counter in arbitrary contexts.
The continuation may inspect every capture, change registers, or fail. -/

namespace Regpat.Machine
open Source

variable {C : Type}

/-- Try the continuation at every success in order, stopping at the first hit. -/
def select (t : Tree (Cursor C)) (k : Cont C) : Option (Cursor C) :=
  t.results.findSome? k

@[simp] theorem select_fail (k : Cont C) : select .fail k = none := rfl

@[simp] theorem select_hit (s : Cursor C) (k : Cont C) : select (.hit s) k = k s := by
  simp only [select, Tree.results, List.findSome?_cons]
  cases k s <;> rfl

@[simp] theorem select_choice (x y : Tree (Cursor C)) (k : Cont C) :
    select (.choice x y) k = (select x k).or (select y k) := by
  simp [select, Tree.results]

theorem select_bind (x : Tree (Cursor C)) (f : Language C) (k : Cont C) :
    select (x.bind f) k = select x (fun t => select (f t) k) := by
  induction x with
  | fail => rfl
  | hit s => simp [Tree.bind]
  | step _ ih => exact ih
  | choice x y ih jh => simp [Tree.bind, ih, jh]

theorem select_congr (x : Tree (Cursor C)) (f g : Cont C)
    (eq : ∀ s ∈ x.results, f s = g s) : select x f = select x g := by
  induction x with
  | fail => rfl
  | hit s => simpa using eq s (by simp [Tree.results])
  | step _ ih => exact ih eq
  | choice x y ih jh =>
    rw [select_choice, select_choice, ih fun s hs => eq s (List.mem_append_left _ hs),
        jh fun s hs => eq s (List.mem_append_right _ hs)]

theorem select_some (x : Tree (Cursor C)) : select x some = x.results.head? := by
  unfold select
  cases x.results <;> rfl

private def lift (k : Cont C) (s : Cursor C) : Tree (Cursor C) :=
  match k s with
  | none => .fail
  | some t => .hit t

private theorem lift_dfs (k : Cont C) (s : Cursor C) : (lift k s).dfs = k s := by
  cases eq : k s <;> simp [lift, eq, Tree.dfs]

/-- The probe sequence of the machine agrees with individual copies,
even when the first few endpoints fail in the continuation. -/
theorem offsets_correct (a : Labels C) (pc : Nat) (s : Cursor C) (k : Cont C) :
    (offsets a pc s).findSome? (fun i => k ⟨i, s.captures⟩) = select (a.atom pc s) k := by
  have interval (zero : a.width pc s.captures = 0) : a.low pc ≤ a.limit pc s := by
    cases h : a.high pc with
    | none => simp [Labels.limit, h, zero]
    | some n => simpa [Labels.limit, h] using a.interval pc n h
  let n := if a.width pc s.captures = 0 then 0 else
    count (primitive (a.width pc) (a.accepts pc)) (a.limit pc s) s
  have maximal (positive : 0 < a.width pc s.captures) :
      GreedyCount (a.accepts pc) s (a.width pc s.captures) (a.limit pc s) n := by
    rw [greedy_count_exact]
    simp [n, Nat.ne_of_gt positive]
  have choice := choices_first (a.priority pc) (a.width pc) (a.accepts pc) s
    (a.low pc) (a.limit pc s) n interval maximal (lift k)
  have step : stepwise (a.priority pc) (primitive (a.width pc) (a.accepts pc))
      (a.low pc) (a.limit pc s) s (lift k) = (a.atom pc s).bind (lift k) := by
    unfold stepwise Labels.atom
    dsimp only
    split <;> rfl
  rw [step, ← Tree.dfs_first, Tree.bind_first] at choice
  simp only [lift_dfs] at choice
  exact choice

private theorem select_copy (p : Preference) (lo : Nat)
    (leave take : Tree (Cursor C)) (k : Cont C) :
    select (if 0 < lo then take else optionalChoice p leave take) k =
      decideCopy p lo (select leave k) (select take k) := by
  by_cases h : 0 < lo <;> cases p <;> simp [decideCopy, h, optionalChoice, Option.orElse_eq_or]

def Implements (a : Labels C) (run : Action C) (source : Language C) : Prop :=
  ∀ (k : Cont C) s, s.pos ≤ a.last → run k s = select (source s) k

private theorem iterate_capped (a : Labels C) (pc closeAt room : Nat) (space : 0 < room)
    {body : Language C} {run : Action C} (bodyRun : Implements a run body)
    (bounds : Bounded a.last body) {tail : Language C} {after k : Cont C}
    (rest : ∀ s : Cursor C, s.pos ≤ a.last → after s = select (tail s) k)
    (hi lo : Nat) (s : Cursor C) (fit : s.pos ≤ a.last) :
    iterate a pc closeAt room run after hi lo s =
      select (cappedGroup (a.priority closeAt) (a.captured pc body) tail a.last hi lo s) k := by
  induction hi using Nat.strongRecOn generalizing lo s with
  | ind hi ih =>
    cases hi with
    | zero =>
      rw [iterate, cappedGroup]
      split
      · exact rest s fit
      · rfl
    | succ hi =>
      rw [iterate, cappedGroup]
      simp only [Nat.ne_of_gt space, or_false]
      split
      · rfl
      ·
        rw [select_copy, rest s fit, bodyRun _ _ fit, select_bind]
        congr 1
        unfold Labels.captured
        rw [select_bind]
        apply select_congr
        intro t mem
        obtain ⟨_, bound⟩ := bounds s fit t mem
        simp only [select_hit, Labels.close]
        split
        · exact rest _ bound
        · exact ih _ (by omega) _ _ bound

theorem iterate_correct (a : Labels C) (pc closeAt room : Nat) (space : 0 < room)
    {body tail : Language C} {run next : Action C}
    (bodyRun : Implements a run body) (bounds : Bounded a.last body)
    (rest : Implements a next tail) (k : Cont C) (s : Cursor C) (fit : s.pos ≤ a.last) :
    iterate a pc closeAt room run (next k) (a.budget closeAt s) (a.low closeAt) s =
      select (a.group pc closeAt body tail s) k := by
  rw [iterate_capped a pc closeAt room space bodyRun bounds (rest k) _ _ _ fit,
      capped_eq _ _ _ _ (Labels.captured_bounded pc bounds) s fit]
  rfl

end Regpat.Machine
