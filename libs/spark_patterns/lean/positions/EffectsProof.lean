import Effects
import Tokens

/-! Interpret the existing token grammar with the total SPARK equations.
The traversal, input fold and label tests belong to the native Lean model. -/

open Glushkov
namespace Ada.Regexp_Effects

def observe (r : Glushkov.Effect) (j : Nat) : Effect :=
  ⟨r.nullable, r.first j, r.markedLast, r.targets j⟩

def ops (active : Bits) (j : Nat) : Algebra Effect where
  zero := None
  eps := Epsilon
  leaf i := Leaf (j == i) (active i)
  choose := Choose
  join := Join
  multiply x q := Multiply x (match q with
    | .once => .Once'
    | .maybe => .Maybe'
    | .star => .Star'
    | .plus => .Plus')

/-- Every operation commutes with observation at one output position.
No reachability hypothesis on the incoming frontier is needed. -/
theorem respects (active : Bits) (j : Nat) :
    Respects (fun e => observe (e.effect active) j) syntaxOps (ops active j) := by
  constructor
  · rfl
  · rfl
  · intro; rfl
  · intros; rfl
  · intros
    simp only [observe, syntaxOps, Expr.effect, Glushkov.Effect.cat, unionIf_eq, ops, Join]
  · intro x q
    cases q <;> simp [observe, syntaxOps, Expr.effect, Glushkov.Effect.opt,
      Glushkov.Effect.loop, unionIf_eq, ops, Multiply]
    all_goals cases (x.effect active).nullable <;> rfl

variable {α : Type} (code : Code α)

def advance (active : Bits) (a : α) : Bits :=
  fun j => Intersect (Eligible (interpret (ops active j) code) (active 0))
    (testLetter code j a)

theorem advance_eq :
    advance code = (interpret syntaxOps code).advance (testLetter code) := by
  funext active a j
  simp only [advance, (respects active j).interpret, observe, Eligible, Intersect,
    Expr.advance, Glushkov.Effect.advance, Glushkov.Effect.eligible, unionIf_eq]

def language (w : List α) : Bool :=
  let active := w.foldl (advance code) initial
  code.isEmpty || Final (interpret (ops active 0) code) (active 0)

theorem language_correct (w : List α) :
    language code w ↔ code = [] ∨ interpret (languageOps (testLetter code)) code w := by
  rw [(language_respects _).interpret, ← Expr.test_correct (interpreted_wellFormed code)]
  simp only [language, advance_eq, (respects _ _).interpret, observe, Final, Expr.test,
    Glushkov.Effect.accepting, Bool.or_eq_true, List.isEmpty_iff]

end Ada.Regexp_Effects
