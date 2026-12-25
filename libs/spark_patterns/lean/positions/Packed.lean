import Tokens

/-! Finite rows of 64-bit chunks, corresponding to Regexp_Positions.
A word is interpreted by its Boolean values at the 64 bit indices. -/

namespace Glushkov

abbrev Bit := Fin 64
abbrev Chunk (n : Nat) := Fin (n / 64 + 1)
abbrev Row (n : Nat) := Chunk n → Bit → Bool

variable {α : Type} {n : Nat}

def position (b j : Nat) := b * 64 + j

/-- Extend a finite row by false beyond its last word. -/
def unpack (A : Row n) (i : Nat) : Bool :=
  if h : i / 64 < n / 64 + 1 then
    A ⟨i / 64, h⟩ ⟨i % 64, by omega⟩
  else false

theorem unpack_bit (A : Row n) (b : Chunk n) (j : Bit) :
    unpack A (position b.val j.val) = A b j := by
  have div : position b.val j.val / 64 = b.val := by unfold position; omega
  have rem : position b.val j.val % 64 = j.val := by unfold position; omega
  simp [unpack, div, rem, b.isLt]

theorem unpack_zero (A : Row n) : unpack A 0 = A 0 0 := by
  simp [unpack]

/-- Evaluate the two output sets at local indices of a single chunk.
The nullable and marked-last bits are independent of the output chunk. -/
def Effect.word (r : Effect) (b : Nat) : Effect :=
  { r with
    first := fun j => r.first (position b j)
    targets := fun j => r.targets (position b j) }

def wordOps (A : Bits) (b : Nat) : Algebra Effect where
  zero := .zero
  eps := .eps
  leaf i := {
    nullable := false
    first := fun j => position b j == i
    markedLast := A i
    targets := fun _ => false }
  choose := .alt
  join := .cat
  multiply r q := match q with
    | .once => r
    | .maybe => r.opt
    | .star => r.loop true
    | .plus => r.loop r.nullable

theorem word_respects (A : Bits) (b : Nat) :
    Respects (fun e => (e.effect A).word b) syntaxOps (wordOps A b) := by
  constructor
  · rfl
  · rfl
  · intro; rfl
  · intros; rfl
  · intros; rfl
  · intro x q; cases q <;> rfl

def project (code : Code α) (A : Row code.length) (b : Chunk code.length) : Effect :=
  interpret (wordOps (unpack A) b.val) code

theorem project_word (code : Code α) (A : Row code.length) (b : Chunk code.length) :
    project code A b = ((interpret syntaxOps code).effect (unpack A)).word b.val :=
  (word_respects (unpack A) b.val).interpret code

/-- The exact image of A in output word b. A need not be reachable. -/
theorem project_fields (code : Code α) (A : Row code.length) (b : Chunk code.length) :
    let r := project code A b
    let F := (interpret syntaxOps code).fragment
    (r.nullable ↔ F.nullable) ∧
    (∀ j : Bit, r.first j.val ↔ F.first (position b.val j.val)) ∧
    (r.markedLast ↔ hit (unpack A) F.last) ∧
    (∀ j : Bit, r.targets j.val ↔ hit (unpack A) (fun i => F.follow i (position b.val j.val))) := by
  rw [project_word]
  have h := (interpret syntaxOps code).projects (unpack A)
  exact ⟨h.nullable, fun _ => h.first _, h.markedLast, fun _ => h.targets _⟩

def start (n : Nat) : Row n :=
  fun b j => b.val == 0 && j.val == 0

def move (code : Code α) (A : Row code.length) (a : α) : Row code.length :=
  fun b j =>
    let r := project code A b
    unionIf (A 0 0) (r.targets j.val) (r.first j.val) &&
      testLetter code (position b.val j.val) a

def reached (code : Code α) (w : List α) : Row code.length :=
  w.foldl (move code) (start code.length)

def accepting (code : Code α) (A : Row code.length) : Bool :=
  let r := project code A 0
  code.isEmpty || (r.markedLast || (A 0 0 && r.nullable))

def language (code : Code α) (w : List α) := accepting code (reached code w)

theorem unpack_start (n : Nat) : unpack (start n) = initial := by
  funext i
  apply Bool.eq_iff_iff.mpr
  simp [unpack, start, initial]
  omega

theorem test_past_end {code : Code α} {i : Nat} (past : code.length < i) (a : α) :
    testLetter code i a = false := by
  cases i with
  | zero => rfl
  | succ i =>
    simp [testLetter, List.getElem?_eq_none (by omega : code.length ≤ i)]

theorem move_bit (code : Code α) (A : Row code.length) (a : α)
    (b : Chunk code.length) (j : Bit) :
    move code A a b j = (interpret syntaxOps code).advance
      (testLetter code) (unpack A) a (position b.val j.val) := by
  simp [move, project_word, Expr.advance, Effect.advance, Effect.eligible, Effect.word, unpack_zero]

theorem unpack_move (code : Code α) (A : Row code.length) (a : α) :
    unpack (move code A a) =
      (interpret syntaxOps code).advance (testLetter code) (unpack A) a := by
  funext i
  rw [unpack]
  split
  · rw [move_bit]
    have restore : position (i / 64) (i % 64) = i := by unfold position; omega
    exact congrArg _ restore
  · have past : code.length < i := by omega
    simp [Expr.advance, Effect.advance, test_past_end past]

private theorem unpack_fold (code : Code α) (A : Row code.length) (w : List α) :
    unpack (w.foldl (move code) A) =
      w.foldl ((interpret syntaxOps code).advance (testLetter code)) (unpack A) := by
  induction w generalizing A with
  | nil => rfl
  | cons a w ih => simp only [List.foldl_cons, ih, unpack_move]

theorem unpack_reached (code : Code α) (w : List α) :
    unpack (reached code w) =
      w.foldl ((interpret syntaxOps code).advance (testLetter code)) initial := by
  rw [reached, unpack_fold, unpack_start]

/-- The prefix recurrence used by Reached in the SPARK model. -/
theorem reached_succ (code : Code α) (w : List α) (k : Nat) (hk : k < w.length) :
    reached code (w.take (k + 1)) = move code (reached code (w.take k)) w[k] := by
  rw [List.take_succ_eq_append_getElem hk]
  simp only [reached, List.foldl_append, List.foldl_cons, List.foldl_nil]

theorem reached_bit (code : Code α) (w : List α) (b : Chunk code.length) (j : Bit) :
    reached code w b j ↔
      (interpret syntaxOps code).fragment.Reach (testLetter code) w (position b.val j.val) := by
  rw [← unpack_bit (reached code w) b j, unpack_reached]
  have inv := Expr.frontier (label := testLetter code)
    (interpreted_wellFormed code) initial_frontier w
  exact inv _

/-- For either dialect, the whole-word matcher agrees with denoting each
token as an ordinary language. GNAT gives empty code a separate rule. -/
theorem language_correct (code : Code α) (w : List α) :
    language code w ↔ code = [] ∨ interpret (languageOps (testLetter code)) code w := by
  rw [(language_respects _).interpret, ← Expr.test_correct (interpreted_wellFormed code)]
  simp only [language, accepting, project_word, Effect.word, Expr.test, Effect.accepting,
    ← unpack_reached, unpack_zero, Bool.or_eq_true, List.isEmpty_iff]

end Glushkov
