import Frontier

/-! The same group traversal interprets tokens as syntax, languages or effects.
Offsets count tokens already processed. A close consumes one token and applies
its multiplier to the entire choice. -/

namespace Glushkov

inductive Multiplier where
  | once | maybe | star | plus

inductive Symbol (α : Type) where
  | letter (accepts : α → Bool) (q : Multiplier)
  | opening
  | bar
  | close (q : Multiplier)

abbrev Code (α : Type) := List (Symbol α)

variable {α β γ : Type}

/-- The labels use one-based positions. Only Letter tokens consume input. -/
def testLetter (code : Code α) : Label α
  | 0, _ => false
  | i + 1, a => match code[i]? with
    | some (.letter f _) => f a
    | _ => false

structure Algebra (β : Type) where
  zero : β
  eps : β
  leaf : Nat → β
  choose : β → β → β
  join : β → β → β
  multiply : β → Multiplier → β

structure Result (β : Type) (offset : Nat) where
  value : β
  through : Nat
  advanced : offset ≤ through

def Result.widen {start offset : Nat} (r : Result β offset) (h : start ≤ offset) :
    Result β start := ⟨r.value, r.through, Nat.le_trans h r.advanced⟩

/-- The equations of Regexp_Positions.Denotation. The recursive result
carries a proof of progress past the opening delimiter, so no fuel is needed. -/
def denote (alg : Algebra β) (code : Code α) (offset : Nat) (sum term : β) :
    Result β offset :=
  if h : offset < code.length then
    let i := offset + 1
    match code[offset] with
    | .letter _ q =>
      (denote alg code i sum (alg.join term (alg.multiply (alg.leaf i) q))).widen
        (Nat.le_succ offset)
    | .opening =>
      let child := denote alg code i alg.zero alg.eps
      (denote alg code child.through sum (alg.join term child.value)).widen
        (Nat.le_trans (Nat.le_succ offset) child.advanced)
    | .close q =>
      ⟨alg.multiply (alg.choose sum term) q, i, Nat.le_succ offset⟩
    | .bar =>
      (denote alg code i (alg.choose sum term) alg.eps).widen (Nat.le_succ offset)
  else
    ⟨alg.choose sum term, offset, Nat.le_refl _⟩
termination_by code.length - offset
decreasing_by
  all_goals first | omega | exact Nat.sub_lt_sub_left h child.advanced

def interpret (alg : Algebra β) (code : Code α) : β :=
  (denote alg code 0 alg.zero alg.eps).value

def Result.map {offset : Nat} (r : Result β offset) (f : β → γ) : Result γ offset :=
  ⟨f r.value, r.through, r.advanced⟩

private theorem Result.ext {offset : Nat} {x y : Result β offset}
    (value : x.value = y.value) (through : x.through = y.through) : x = y := by
  cases x; cases y; congr

structure Respects (f : β → γ) (src : Algebra β) (dst : Algebra γ) : Prop where
  zero : f src.zero = dst.zero
  eps : f src.eps = dst.eps
  leaf : ∀ i, f (src.leaf i) = dst.leaf i
  choose : ∀ x y, f (src.choose x y) = dst.choose (f x) (f y)
  join : ∀ x y, f (src.join x y) = dst.join (f x) (f y)
  multiply : ∀ x q, f (src.multiply x q) = dst.multiply (f x) q

variable {f : β → γ} {src : Algebra β} {dst : Algebra γ}

/-- A change of interpretation commutes with the entire traversal,
including the returned offset and calls nested under Open. -/
theorem Respects.denote (hom : Respects f src dst)
    (code : Code α) (offset : Nat) (sum term : β) :
    Glushkov.denote dst code offset (f sum) (f term) =
      (Glushkov.denote src code offset sum term).map f := by
  rw [Glushkov.denote, Glushkov.denote]
  by_cases h : offset < code.length
  · simp only [h, ↓reduceDIte]
    cases code[offset] with
    | letter _ q =>
      simp only [← hom.leaf, ← hom.multiply, ← hom.join]
      rw [hom.denote code (offset + 1)]
      rfl
    | bar =>
      simp only [← hom.choose, ← hom.eps]
      rw [hom.denote code (offset + 1)]
      rfl
    | close q =>
      simp [Result.map, hom.choose, hom.multiply]
    | opening =>
      have child := hom.denote code (offset + 1) src.zero src.eps
      have later := hom.denote code (Glushkov.denote src code (offset + 1) src.zero src.eps).through
        sum (src.join term (Glushkov.denote src code (offset + 1) src.zero src.eps).value)
      apply Result.ext <;> simp only [Result.widen, ← hom.zero, ← hom.eps, child,
        Result.map, ← hom.join]
      all_goals
        rw [← hom.zero, ← hom.eps, child]
        simp only [Result.map, later]
  · simp [h, Result.map, hom.choose]
termination_by code.length - offset
decreasing_by
  all_goals first
    | omega
    | exact Nat.sub_lt_sub_left h (Glushkov.denote src code (offset + 1) src.zero src.eps).advanced

theorem Respects.interpret (hom : Respects f src dst) (code : Code α) :
    Glushkov.interpret dst code = f (Glushkov.interpret src code) := by
  unfold Glushkov.interpret
  rw [← hom.zero, ← hom.eps, hom.denote]
  rfl

def syntaxOps : Algebra Expr where
  zero := .zero
  eps := .eps
  leaf := .leaf
  choose := .alt
  join := .cat
  multiply x q := match q with
    | .once => x
    | .maybe => .opt x
    | .star => .star x
    | .plus => .plus x

/-- Direct language interpretation, independent of position sets. -/
def languageOps (label : Label α) : Algebra (Language α) where
  zero _ := False
  eps w := w = []
  leaf p w := ∃ a, w = [a] ∧ label p a
  choose X Y w := X w ∨ Y w
  join := product
  multiply X q := match q with
    | .once => X
    | .maybe => fun w => w = [] ∨ X w
    | .star => Many X
    | .plus => product X (Many X)

theorem language_respects (label : Label α) :
    Respects (fun e => e.language label) syntaxOps (languageOps label) := by
  constructor
  · rfl
  · rfl
  · intro; rfl
  · intros; rfl
  · intros; rfl
  · intro x q; cases q <;> rfl

/-- Every leaf of e is in (lo, hi]. The gap between sibling intervals
provides the disjointness required in the path theorem. -/
structure Indexed (e : Expr) (lo hi : Nat) : Prop where
  ordered : lo ≤ hi
  wellFormed : e.WellFormed
  inside : ∀ ⦃p⦄, e.fragment.support p → lo < p ∧ p ≤ hi

namespace Indexed

variable {lo mid hi : Nat} {x y : Expr}

theorem zero (lo : Nat) : Indexed .zero lo lo :=
  ⟨Nat.le_refl _, trivial, fun _ h => False.elim h⟩

theorem eps (h : lo ≤ hi) : Indexed .eps lo hi :=
  ⟨h, trivial, fun _ bad => False.elim bad⟩

theorem letter (i : Nat) : Indexed (.leaf (i + 1)) i (i + 1) := by
  refine ⟨Nat.le_succ _, Nat.succ_ne_zero _, ?_⟩
  intro p h
  have : p = i + 1 := h
  omega

theorem wider (h : Indexed x lo hi) : Indexed x lo (hi + 1) := by
  refine ⟨Nat.le_succ_of_le h.ordered, h.wellFormed, ?_⟩
  intro p hp
  obtain ⟨h₁, h₂⟩ := h.inside hp
  exact ⟨h₁, Nat.le_succ_of_le h₂⟩

theorem apart (a : Indexed x lo mid) (b : Indexed y mid hi) :
    x.fragment.Disjoint y.fragment :=
  fun _ l r => Nat.not_lt_of_ge (a.inside l).2 (b.inside r).1

theorem either (a : Indexed x lo mid) (b : Indexed y mid hi) :
    ∀ ⦃p⦄, x.fragment.support p ∨ y.fragment.support p → lo < p ∧ p ≤ hi := by
  rintro p (left | right)
  · obtain ⟨l, r⟩ := a.inside left
    exact ⟨l, Nat.le_trans r b.ordered⟩
  · obtain ⟨l, r⟩ := b.inside right
    exact ⟨Nat.lt_of_le_of_lt a.ordered l, r⟩

theorem choose (a : Indexed x lo mid) (b : Indexed y mid hi) :
    Indexed (syntaxOps.choose x y) lo hi :=
  ⟨Nat.le_trans a.ordered b.ordered, ⟨a.wellFormed, b.wellFormed, a.apart b⟩, a.either b⟩

theorem join (a : Indexed x lo mid) (b : Indexed y mid hi) :
    Indexed (syntaxOps.join x y) lo hi :=
  ⟨Nat.le_trans a.ordered b.ordered, ⟨a.wellFormed, b.wellFormed, a.apart b⟩, a.either b⟩

theorem multiply (a : Indexed x lo hi) (q : Multiplier) :
    Indexed (syntaxOps.multiply x q) lo hi := by
  cases q <;> exact ⟨a.ordered, a.wellFormed, a.inside⟩

end Indexed

/-- Sum occupies (lo, mid], Term occupies (mid, offset]. No token is
reused as a consuming position, even across nested groups and alternatives. -/
theorem indexed_denote (code : Code α) (offset : Nat) {sum term : Expr} {lo mid : Nat}
    (bound : offset ≤ code.length) (s : Indexed sum lo mid) (t : Indexed term mid offset) :
    let result := denote syntaxOps code offset sum term
    Indexed result.value lo result.through ∧ result.through ≤ code.length := by
  rw [denote]
  by_cases h : offset < code.length
  · simp only [h, ↓reduceDIte]
    cases code[offset] with
    | letter _ q =>
      exact indexed_denote code (offset + 1) h s (t.join ((Indexed.letter offset).multiply q))
    | bar =>
      exact indexed_denote code (offset + 1) h (s.choose t) (.eps (Nat.le_succ offset))
    | close q => exact ⟨((s.choose t).multiply q).wider, h⟩
    | opening =>
      have child := indexed_denote code (offset + 1) h (.zero offset) (.eps (Nat.le_succ offset))
      exact indexed_denote code _ child.2 s (t.join child.1)
  · simp only [h, ↓reduceDIte]
    exact ⟨s.choose t, bound⟩
termination_by code.length - offset
decreasing_by
  all_goals first
    | omega
    | exact Nat.sub_lt_sub_left h (denote syntaxOps code (offset + 1) .zero .eps).advanced

theorem interpreted_wellFormed (code : Code α) : (interpret syntaxOps code).WellFormed :=
  (indexed_denote code 0 (Nat.zero_le _) (.zero 0) (.eps (Nat.le_refl _))).1.wellFormed

/-- The scanner increments Depth at Open, decrements at Close and
rejects any attempt to close a group at depth zero. -/
def Symbol.delta : Symbol α → Int
  | .opening => 1
  | .close _ => -1
  | _ => 0

def depth (code : Code α) (n : Nat) := ((code.take n).map Symbol.delta).sum

private theorem depth_succ (code : Code α) (i : Nat) (h : i < code.length) :
    depth code (i + 1) = depth code i + code[i].delta := by
  unfold depth
  rw [List.take_succ_eq_append_getElem h, List.map_append, List.sum_append]
  simp

/-- A return before the end must have closed the group being processed. -/
private theorem early_return (alg : Algebra β) (code : Code α)
    (i : Nat) (x y : β) :
    let r := denote alg code i x y
    r.through < code.length → depth code r.through = depth code i - 1 := by
  rw [denote]
  by_cases h : i < code.length
  · have step := depth_succ code i h
    simp only [h, ↓reduceDIte]
    cases kind : code[i] with
    | letter _ q =>
      simp [kind, Symbol.delta] at step
      intro lt
      exact (early_return alg code (i + 1) x (alg.join y (alg.multiply (alg.leaf (i + 1)) q))
        lt).trans (by rw [step])
    | bar =>
      simp [kind, Symbol.delta] at step
      intro lt
      exact (early_return alg code (i + 1) (alg.choose x y) alg.eps lt).trans (by rw [step])
    | close q =>
      simp [kind, Symbol.delta] at step
      intro
      exact step
    | opening =>
      simp [kind, Symbol.delta] at step
      let child := denote alg code (i + 1) alg.zero alg.eps
      let rest := denote alg code child.through x (alg.join y child.value)
      change rest.through < code.length → depth code rest.through = _
      intro lt
      have past : child.through < code.length := Nat.lt_of_le_of_lt rest.advanced lt
      have childDepth : depth code child.through = depth code (i + 1) - 1 :=
        early_return alg code (i + 1) alg.zero alg.eps past
      have restDepth : depth code rest.through = depth code child.through - 1 :=
        early_return alg code child.through x (alg.join y child.value) lt
      omega
  · simp [h]
termination_by code.length - i
decreasing_by
  all_goals first | omega | exact Nat.sub_lt_sub_left h child.advanced

/-- Nonnegative depth for every prefix suffices to exclude an early return
at the root. The scanner also enforces zero final depth. -/
theorem consumes_all (code : Code α)
    (safe : ∀ n, n ≤ code.length → 0 ≤ depth code n) :
    (denote syntaxOps code 0 .zero .eps).through = code.length := by
  have le := (indexed_denote code 0 (Nat.zero_le _) (.zero 0) (.eps (Nat.le_refl _))).2
  apply Nat.le_antisymm le
  apply Nat.le_of_not_gt
  intro lt
  have down := early_return syntaxOps code 0 .zero .eps lt
  have start : depth code 0 = 0 := rfl
  have := safe _ le
  omega

end Glushkov
