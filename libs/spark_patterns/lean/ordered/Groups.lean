import Repetition

/-! Repeating a group can change captures even on empty successes.
Each body produces all its ordered results, with the closing capture
already written. A later failure may cause another result to be tried. -/

namespace Regpat

variable {C R : Type}

private theorem Tree.bind_congr {X : Type} (t : Tree X) (f g : X → Tree R)
    (agree : ∀ x ∈ t.results, f x = g x) : t.bind f = t.bind g := by
  induction t with
  | fail => rfl
  | hit x => exact agree x (by simp [Tree.results])
  | step _ ih => exact congrArg Tree.step (ih agree)
  | choice left right a b =>
    rw [Tree.bind, Tree.bind, a fun x member => agree x (List.mem_append_left _ member),
        b fun x member => agree x (List.mem_append_right _ member)]

/-- One Enter_Or_Exit decision. Suspended decrements both bounds.
On return, Finish leaves the group at once if the body matched empty
and no required copies remain. -/
def repeatGroup (p : Preference) (body : Cursor C → Tree (Cursor C))
    (k : Cursor C → Tree R) : Nat → Nat → Cursor C → Tree R
  | 0, lo, s => if lo = 0 then k s else .fail
  | hi + 1, lo, s =>
    if hi + 1 < lo then .fail else
      let enter := (body s).bind fun t =>
        if t.pos = s.pos ∧ lo - 1 = 0 then k t
        else repeatGroup p body k hi (lo - 1) t
      if 0 < lo then enter else optionalChoice p (k s) enter

/-- Any two budgets at least remaining bytes + Low + 1 give the same
ordered decision tree, including the captures of empty matches. -/
theorem group_budget (p : Preference) (body : Cursor C → Tree (Cursor C))
    (k : Cursor C → Tree R) (last : Nat)
    (bounds : ∀ s, s.pos ≤ last → ∀ t ∈ (body s).results, s.pos ≤ t.pos ∧ t.pos ≤ last)
    (s : Cursor C) (inside : s.pos ≤ last) (lo a b : Nat)
    (enoughA : last - s.pos + lo + 1 ≤ a) (enoughB : last - s.pos + lo + 1 ≤ b) :
    repeatGroup p body k a lo s = repeatGroup p body k b lo s := by
  induction a generalizing b s lo with
  | zero => omega
  | succ a ih =>
    cases b with
    | zero => omega
    | succ b =>
      let resume := fun hi (t : Cursor C) =>
        if t.pos = s.pos ∧ lo - 1 = 0 then k t
        else repeatGroup p body k hi (lo - 1) t
      have enter : (body s).bind (resume a) = (body s).bind (resume b) := by
        apply Tree.bind_congr
        intro t mem
        obtain ⟨mono, limit⟩ := bounds s inside t mem
        dsimp only [resume]
        split
        · rfl
        · exact ih t limit (lo - 1) b (by omega) (by omega)
      have okA : ¬ a + 1 < lo := by omega
      have okB : ¬ b + 1 < lo := by omega
      simp only [repeatGroup, ite_eq_right okA, ite_eq_right okB]
      rw [enter]

/-- The machine may discard excess budget after every successful copy.
This keeps the residual count small, even for an unbounded group. -/
def cappedGroup (p : Preference) (body : Cursor C → Tree (Cursor C))
    (k : Cursor C → Tree R) (last : Nat) : Nat → Nat → Cursor C → Tree R
  | 0, lo, s => if lo = 0 then k s else .fail
  | hi + 1, lo, s =>
    if hi + 1 < lo then .fail else
      let enter := (body s).bind fun t =>
        if t.pos = s.pos ∧ lo - 1 = 0 then k t
        else cappedGroup p body k last (min hi (last - t.pos + (lo - 1) + 1)) (lo - 1) t
      if 0 < lo then enter else optionalChoice p (k s) enter
termination_by hi _ _ => hi
decreasing_by omega

/-- In particular the cap does not relax a smaller finite upper bound.
Both trees include the captures and the complete continuation. -/
theorem capped_eq (p : Preference) (body : Cursor C → Tree (Cursor C))
    (k : Cursor C → Tree R) (last : Nat)
    (bounds : ∀ s, s.pos ≤ last → ∀ t ∈ (body s).results, s.pos ≤ t.pos ∧ t.pos ≤ last)
    (s : Cursor C) (inside : s.pos ≤ last) (hi lo : Nat) :
    cappedGroup p body k last hi lo s = repeatGroup p body k hi lo s := by
  induction hi using Nat.strongRecOn generalizing s lo with
  | ind hi ih =>
    cases hi with
    | zero => rw [cappedGroup, repeatGroup]
    | succ hi =>
      rw [cappedGroup, repeatGroup]
      split
      · rfl
      · have enter :
            ((body s).bind fun t =>
                if t.pos = s.pos ∧ lo - 1 = 0 then k t
                else cappedGroup p body k last (min hi (last - t.pos + (lo - 1) + 1)) (lo - 1) t) =
              ((body s).bind fun t =>
                if t.pos = s.pos ∧ lo - 1 = 0 then k t
                else repeatGroup p body k hi (lo - 1) t) := by
          apply Tree.bind_congr
          intro t mem
          obtain ⟨_, limit⟩ := bounds s inside t mem
          split
          · rfl
          · rw [ih _ (by omega) t limit (lo - 1)]
            by_cases small : hi ≤ last - t.pos + (lo - 1) + 1
            · rw [Nat.min_eq_left small]
            · exact group_budget p body k last bounds t limit _ _ _ (by omega) (by omega)
        simp only [enter]

end Regpat
