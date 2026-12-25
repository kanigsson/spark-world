import Priorities

/-! An unanchored scan tries starting offsets left to right, including
the final input boundary. A required first byte can remove impossible
starts. Information about later offsets is deliberately one-sided. -/

namespace Regpat

variable {R : Type}

def successes (trial : Nat → Tree R) (lo last : Nat) : List R :=
  (List.range' lo (last + 1 - lo)).flatMap fun i => (trial i).results

def scan (trial : Nat → Tree R) (lo last : Nat) : Option R :=
  probe .lazy lo last fun i => (trial i).dfs

theorem scan_first (trial : Nat → Tree R) (lo last : Nat) :
    scan trial lo last = (successes trial lo last).head? := by
  simp only [scan, probe, indices, Tree.dfs_first, successes, List.head?_flatMap]

/-- Skip a block only if every start skipped by the jump fails. A match
at next is kept. No assumption is made about its suffix or captures. -/
theorem skip_block (trial : Nat → Tree R) {lo next last : Nat}
    (forward : lo ≤ next) (bounded : next ≤ last + 1)
    (skip : ∀ i, lo ≤ i → i < next → (trial i).dfs = none) :
    scan trial next last = scan trial lo last := by
  have split : indices .lazy lo last =
      List.range' lo (next - lo) ++ indices .lazy next last := by
    have join := List.range'_append (s := lo) (step := 1)
      (m := next - lo) (n := last + 1 - next)
    rw [Nat.one_mul, Nat.add_sub_of_le forward,
        show next - lo + (last + 1 - next) = last + 1 - lo by omega] at join
    exact join.symm
  have failed : (List.range' lo (next - lo)).findSome? (fun i => (trial i).dfs) = none := by
    rw [List.findSome?_eq_none_iff]
    intro i hi
    obtain ⟨lower, upper⟩ := List.mem_range'_1.mp hi
    exact skip i lower (by omega)
  simp only [scan, probe, split, List.findSome?_append, failed, Option.none_or]

/-- If the first byte may match, keep the original trial, even if the
rest of the expression could still fail. Literal equality can be replaced
by any necessary predicate, including a case-insensitive byte test. -/
theorem first_byte {B : Type} (text : List B) (test : B → Bool)
    (trial : Nat → Tree R) (lo : Nat)
    (necessary : ∀ i r, (trial i).dfs = some r → ∃ b, text[i]? = some b ∧ test b) :
    probe .lazy lo text.length
      (fun i => if text[i]?.any test then (trial i).dfs else none) =
      (successes trial lo text.length).head? := by
  rw [← scan_first, scan]
  apply probe_congr
  intro i _ _
  cases h : (trial i).dfs with
  | none => simp
  | some r =>
    obtain ⟨b, eq, ok⟩ := necessary i r h
    simp [eq, ok]

theorem earliest_start {trial : Nat → Tree R} {lo last : Nat} {r : R}
    (success : scan trial lo last = some r) :
    ∃ i, lo ≤ i ∧ i ≤ last ∧ (trial i).results.head? = some r ∧
      ∀ j, lo ≤ j → j < i → (trial j).results = [] := by
  unfold scan at success
  obtain ⟨i, hi, bound, hit, miss⟩ := probe_priority success
  refine ⟨i, hi, bound, ?_, ?_⟩
  · rw [← Tree.dfs_first]
    exact hit
  · intro j hj before
    rw [← List.head?_eq_none_iff, ← Tree.dfs_first]
    exact miss j hj (by omega) before

private theorem scan_step (trial : Nat → Tree R) {i last : Nat} (h : i ≤ last) :
    scan trial i last = (trial i).dfs.or (scan trial (i + 1) last) := by
  have split : indices .lazy i last = i :: indices .lazy (i + 1) last := by
    simp only [indices, Nat.succ_sub h, List.range'_succ, Nat.succ_sub_succ_eq_sub]
  simp only [scan, probe, split, List.findSome?_cons]
  cases (trial i).dfs <;> rfl

/-- Compose the state interpreter and the outer search. The scanner
may choose any next candidate up to and including the exhaustion
sentinel. On failure it resumes just beyond the attempted candidate. -/
theorem answer_first {S : Type} (decode : S → Node S R)
    (wf : WellFounded (Earlier decode)) (run : S → Option R)
    (equation : ∀ s, run s = (decode s).select run)
    (start : Nat → S) (last : Nat) (next : Nat → Nat)
    (bounds : ∀ i, i ≤ last + 1 → i ≤ next i ∧ next i ≤ last + 1)
    (miss : ∀ i j, i ≤ j → j < next i → run (start j) = none)
    (answer : Nat → Option R)
    (outer : ∀ i, i ≤ last + 1 → answer i =
      if next i ≤ last then
        (run (start (next i))).orElse fun _ => answer (next i + 1)
      else none)
    (lo : Nat) (valid : lo ≤ last + 1) :
    answer lo = (successes (fun i => expansion decode wf (start i)) lo last).head? := by
  let trial := fun i => expansion decode wf (start i)
  have trial_eq (i : Nat) : (trial i).dfs = run (start i) :=
    (Tree.dfs_first _).trans (execution_first decode wf run equation _).symm
  rw [← scan_first]
  change answer lo = scan trial lo last
  induction remaining : last + 1 - lo using Nat.strongRecOn generalizing lo with
  | ind n ih =>
    obtain ⟨le, bound⟩ := bounds lo valid
    have skipped := skip_block trial le bound
      (fun j a b => (trial_eq j).trans (miss lo j a b))
    rw [outer lo valid, ← skipped]
    split
    · next h =>
      rw [scan_step trial h, trial_eq, Option.orElse_eq_or]
      have recCall := ih (last + 1 - (next lo + 1)) (by omega)
        (next lo + 1) (by omega) rfl
      rw [recCall]
    · next h =>
      symm
      rw [scan, probe_none_iff]
      omega

/-- Project successful verdicts only, using the start of each trial for
the whole-match span. Projected results can equal the missing value, so
the decision to retry must be taken before projection. -/
def projected {M : Type} (trial : Nat → Tree R) (project : Nat → R → M)
    (lo last : Nat) : List M :=
  (List.range' lo (last + 1 - lo)).flatMap fun i => (trial i).results.map (project i)

/-- The direct Try_From equations, including empty or reversed windows
and a final candidate limited by the representable result indices.
Only admissible starts need satisfy the single-trial theorem. -/
theorem try_from_first {M : Type} (trial : Nat → Tree R) (solve : Nat → Option R)
    (project : Nat → R → M) (missing : M) (answer : Nat → M) (lo last : Nat)
    (single : ∀ i, lo ≤ i → i ≤ last → solve i = (trial i).results.head?)
    (outer : ∀ i, lo ≤ i → answer i =
      if i > last then missing else
        match solve i with
        | none => answer (i + 1)
        | some r => project i r) :
    answer lo = (projected trial project lo last).head?.getD missing := by
  induction size : last + 1 - lo using Nat.strongRecOn generalizing lo with
  | ind n ih =>
    rw [outer lo (Nat.le_refl _)]
    by_cases done : lo > last
    · simp [done, projected, show last + 1 - lo = 0 by omega]
    · have inside : lo ≤ last := by omega
      have next := ih (last + 1 - (lo + 1)) (by omega) (lo + 1)
        (fun i low => single i (by omega)) (fun i low => outer i (by omega)) rfl
      rw [ite_eq_right done, single lo (Nat.le_refl _) inside, next]
      simp only [projected, Nat.succ_sub inside, List.range'_succ, List.flatMap_cons,
                 List.head?_append, List.head?_map, Nat.succ_sub_succ_eq_sub]
      cases (trial lo).results.head? <;> rfl

end Regpat
