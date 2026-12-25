import PathAlgebra
import Projection

/-! Follow the image of the current frontier, filtering eligible targets
by the next letter. Only the initial frontier contains position zero. -/

namespace Glushkov

variable {α : Type} {label : Label α} {E : Relation} {F : Fragment}
  {r : Effect} {A : Bits} {w : List α} {p q : Nat} {a : α}

theorem Path.nonempty (path : Path E label p w q) : w ≠ [] := by
  cases path <;> simp

/-- Peel the last letter off a nonempty path. The path constructors
themselves process the first letter, to simplify concatenation proofs. -/
theorem Path.splitLast {word : List α} (path : Path E label p word q)
    (hw : word = w ++ [a]) :
    label q a ∧ ((w = [] ∧ p = q) ∨ ∃ i, Path E label p w i ∧ E i q) := by
  induction path generalizing w with
  | single letter =>
    cases w with
    | nil => simp at hw; subst a; exact ⟨letter, .inl ⟨rfl, rfl⟩⟩
    | cons b bs => simp at hw
  | cons letter edge tail ih =>
    cases w with
    | nil =>
      simp only [List.nil_append, List.cons.injEq] at hw
      exact False.elim (tail.nonempty hw.2)
    | cons b bs =>
      simp only [List.cons_append, List.cons.injEq] at hw
      obtain ⟨rfl, eq⟩ := hw
      obtain ⟨ha, h⟩ := ih eq
      rcases h with ⟨rfl, rfl⟩ | ⟨i, rest, last⟩
      · exact ⟨ha, .inr ⟨_, .single letter, edge⟩⟩
      · exact ⟨ha, .inr ⟨i, .cons letter edge rest, last⟩⟩

/-- State q is reached just after processing w. For a nonempty prefix,
there is no requirement yet that q be a final position. -/
def Fragment.Reach (F : Fragment) (label : Label α) (w : List α) (q : Nat) :=
  (w = [] ∧ q = 0) ∨ ∃ p, F.first p ∧ Path F.follow label p w q

theorem Fragment.reach_nil : F.Reach label [] q ↔ q = 0 := by
  constructor
  · rintro (⟨_, h⟩ | ⟨p, _, path⟩)
    · exact h
    · exact False.elim (path.nonempty rfl)
  · exact fun h => .inl ⟨rfl, h⟩

theorem Fragment.reach_zero (fresh : ¬F.support 0) :
    F.Reach label w 0 ↔ w = [] := by
  constructor
  · rintro (⟨h, _⟩ | ⟨p, start, path⟩)
    · exact h
    · exact False.elim (fresh (path.restrict (F.starts start) (fun _ _ _ h => h)).2)
  · exact fun h => .inl ⟨h, rfl⟩

theorem Fragment.reach_pos (fresh : ¬F.support 0) (hq : F.support q) :
    F.Reach label w q ↔ ∃ p, F.first p ∧ Path F.follow label p w q := by
  constructor
  · rintro (⟨_, rfl⟩ | run)
    · contradiction
    · exact run
  · exact Or.inr

theorem Fragment.reach_step (fresh : ¬F.support 0) :
    F.Reach label (w ++ [a]) q ↔
      ((∃ i, F.Reach label w i ∧ F.follow i q) ∨ (F.Reach label w 0 ∧ F.first q)) ∧
      label q a := by
  constructor
  · rintro (⟨eq, _⟩ | ⟨p, start, path⟩)
    · simp at eq
    · obtain ⟨test, h⟩ := path.splitLast rfl
      rcases h with ⟨rfl, rfl⟩ | ⟨i, initial, link⟩
      · exact ⟨.inr ⟨.inl ⟨rfl, rfl⟩, start⟩, test⟩
      · exact ⟨.inl ⟨i, .inr ⟨p, start, initial⟩, link⟩, test⟩
  · rintro ⟨(⟨i, hi, link⟩ | ⟨hz, start⟩), test⟩
    · obtain ⟨p, start, path⟩ := (reach_pos fresh (F.edge link).1).mp hi
      exact .inr ⟨p, start, path.join link (.single test)⟩
    · rw [(reach_zero fresh).mp hz]
      exact .inr ⟨q, start, .single test⟩

theorem Fragment.reach_accepts (fresh : ¬F.support 0) :
    ((∃ i, F.Reach label w i ∧ F.last i) ∨ (F.Reach label w 0 ∧ F.nullable)) ↔
      F.Accepts label w := by
  rw [reach_zero fresh]
  constructor
  · rintro (⟨i, hi, last⟩ | h)
    · obtain ⟨p, start, path⟩ := (reach_pos fresh (F.ends last)).mp hi
      exact .inr ⟨p, i, start, path, last⟩
    · exact .inl h
  · rintro (h | ⟨p, q, start, path, last⟩)
    · exact .inr h
    · exact .inl ⟨q, .inr ⟨p, start, path⟩, last⟩

/-- Boolean frontier operations. -/
def initial (i : Nat) := i == 0

def Effect.eligible (r : Effect) (A : Bits) (j : Nat) :=
  unionIf (A 0) (r.targets j) (r.first j)

def Effect.advance (r : Effect) (label : Label α) (A : Bits) (a : α) : Bits :=
  fun j => r.eligible A j && label j a

def Effect.accepting (r : Effect) (A : Bits) :=
  r.markedLast || (A 0 && r.nullable)

def Expr.advance (e : Expr) (label : Label α) (A : Bits) (a : α) : Bits :=
  (e.effect A).advance label A a

def Expr.test (e : Expr) (label : Label α) (w : List α) : Bool :=
  let A := w.foldl (e.advance label) initial
  (e.effect A).accepting A

/-- The representation invariant after consuming an arbitrary prefix. -/
def Frontier (F : Fragment) (label : Label α) (w : List α) (A : Bits) :=
  ∀ j, A j ↔ F.Reach label w j

theorem initial_frontier : Frontier F label [] initial := by
  intro j
  simp [initial, Fragment.reach_nil]

theorem Projects.advance (proj : Projects r F A) (fresh : ¬F.support 0)
    (inv : Frontier F label w A) (a : α) :
    Frontier F label (w ++ [a]) (r.advance label A a) := by
  intro j
  rw [Fragment.reach_step fresh]
  unfold Frontier at inv
  simp only [Effect.advance, Effect.eligible, unionIf_eq, Bool.and_eq_true, Bool.or_eq_true,
    proj.targets, proj.first, hit, inv]

theorem Projects.accepting (proj : Projects r F A) (fresh : ¬F.support 0)
    (inv : Frontier F label w A) :
    r.accepting A ↔ F.Accepts label w := by
  rw [← Fragment.reach_accepts fresh]
  unfold Frontier at inv
  simp only [Effect.accepting, Bool.or_eq_true, Bool.and_eq_true, proj.markedLast,
    proj.nullable, hit, inv]

theorem Expr.frontier {e : Expr} (hw : e.WellFormed)
    (inv : Frontier e.fragment label w A) (rest : List α) :
    Frontier e.fragment label (w ++ rest) (rest.foldl (e.advance label) A) := by
  induction rest generalizing w A with
  | nil => simpa using inv
  | cons a tail ih =>
    have step := (e.projects A).advance (Expr.fresh hw) inv a
    simpa [Expr.advance] using ih step

/-- End-to-end result from a parsed, well-positioned expression. -/
theorem Expr.test_correct {e : Expr} (hw : e.WellFormed) (label : Label α) (w : List α) :
    e.test label w ↔ e.language label w := by
  rw [← Expr.path_language hw label]
  have inv := Expr.frontier (label := label) hw initial_frontier w
  exact (e.projects _).accepting (Expr.fresh hw) inv

end Glushkov
