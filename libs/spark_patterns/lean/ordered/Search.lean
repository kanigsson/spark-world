import Init

/-! A finite expansion of ordered matching decisions. A successful leaf
returns the whole result, which may include all capture registers. -/

namespace Regpat

variable {S R T : Type}

inductive Tree (R : Type) where
  | fail
  | hit (value : R)
  | step (child : Tree R)
  | choice (left right : Tree R)

namespace Tree

/-- Enumerate every success, preserving priority and duplicates. -/
def results : Tree R → List R
  | .fail => []
  | .hit r => [r]
  | .step t => t.results
  | .choice l r => l.results ++ r.results

/-- Depth-first matching visits the second child only on failure. -/
def dfs : Tree R → Option R
  | .fail => none
  | .hit r => some r
  | .step t => t.dfs
  | .choice l r => l.dfs.orElse fun _ => r.dfs

theorem dfs_first (t : Tree R) : t.dfs = t.results.head? := by
  induction t <;> simp_all [dfs, results, List.head?_append, Option.orElse_eq_or]

/-- A continuation belongs inside each branch that can succeed. -/
def bind (k : R → Tree T) : Tree R → Tree T
  | .fail => .fail
  | .hit r => k r
  | .step t => .step (t.bind k)
  | .choice l r => .choice (l.bind k) (r.bind k)

theorem bind_results (t : Tree R) (k : R → Tree T) :
    (t.bind k).results = t.results.flatMap (fun r => (k r).results) := by
  induction t <;> simp_all [bind, results]

theorem bind_first (t : Tree R) (k : R → Tree T) :
    (t.bind k).dfs = t.results.findSome? (fun r => (k r).dfs) := by
  simp only [dfs_first, bind_results, List.head?_flatMap]

/-- The two subcomputations both start with the saved state. Neither
a failed input offset nor a failed capture update reaches the fallback. -/
theorem rollback (s : S) (left right : S → Tree R) (failed : (left s).dfs = none) :
    (choice (left s) (right s)).dfs = (right s).dfs := by
  simp [dfs, failed]

end Tree

/-- Closing a capture may use both the group's entry state and the
particular child success. The suffix may fail or produce further choices. -/
def group (body : S → Tree S) (close : S → S → S)
    (suffix : S → Tree R) (s : S) : Tree R :=
  (body s).bind fun out => .step (suffix (close s out))

theorem group_first (body : S → Tree S) (close : S → S → S)
    (suffix : S → Tree R) (s : S) :
    (group body close suffix s).dfs =
      (body s).results.findSome? (fun out => (suffix (close s out)).dfs) := by
  simp only [group, Tree.bind_first, Tree.dfs]

/-! An instruction decoder may instead give just the next transition from
each state. The state includes its program interval, offset, captures and
pending continuation. A choice fixes both successors *before* the first
recursive call. A well-founded successor relation suffices for expansion. -/

inductive Node (S R : Type) where
  | reject
  | accept (value : R)
  | jump (next : S)
  | fork (left right : S)

namespace Node

def child : Node S R → S → Prop
  | .reject | .accept _ => fun _ => False
  | .jump u => fun t => t = u
  | .fork u v => fun t => t = u ∨ t = v

def select (run : S → Option R) : Node S R → Option R
  | .reject => none
  | .accept r => some r
  | .jump u => run u
  | .fork u v => (run u).orElse fun _ => run v

def expand : (n : Node S R) → ((t : S) → n.child t → Tree R) → Tree R
  | .reject, _ => .fail
  | .accept r, _ => .hit r
  | .jump u, recCall => .step (recCall u rfl)
  | .fork u v, recCall => .choice (recCall u (.inl rfl)) (recCall v (.inr rfl))

private theorem select_first (n : Node S R) (run : S → Option R)
    (recCall : (t : S) → n.child t → Tree R)
    (ih : ∀ t h, run t = (recCall t h).results.head?) :
    n.select run = (n.expand recCall).results.head? := by
  cases n with
  | reject | accept => rfl
  | jump u => exact ih u rfl
  | fork u v =>
    simp only [select, expand, Tree.results, List.head?_append, Option.orElse_eq_or]
    rw [ih u (.inl rfl), ih v (.inr rfl)]

end Node

def Earlier (decode : S → Node S R) (t s : S) : Prop := (decode s).child t

noncomputable def expansion (decode : S → Node S R)
    (wf : WellFounded (Earlier decode)) : S → Tree R :=
  wf.fix fun s children => (decode s).expand children

/-- A matcher satisfying the local operational equations returns the first
success of the entire well-founded expansion, including its captures. -/
theorem execution_first (decode : S → Node S R) (wf : WellFounded (Earlier decode))
    (run : S → Option R) (equation : ∀ s, run s = (decode s).select run) (s : S) :
    run s = (expansion decode wf s).results.head? := by
  induction s using wf.induction with
  | h s ih =>
    rw [equation, expansion, WellFounded.fix_eq]
    exact Node.select_first _ _ _ ih

end Regpat
