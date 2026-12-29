import EffectsProof
import Packed
import Ada

/-! Interpret the exported sequence equations on finite lists. The Lean
grammar traversal supplies the effect at the requested position. -/

namespace Ada.Regexp_Sequences
open Glushkov

def bits (a : List Bool) : Bits := fun i => Active a i

theorem active_eq (a : List Bool) (i : Nat) :
    bits a i = a[i]?.getD false := by
  unfold bits Active
  split
  · rename_i h
    simp at h
    rw [List.getElem?_eq_getElem (by omega)]
    change a[((i : Int) + 1 - 1).toNat]'_ = a[i]
    simp
  · rename_i h
    simp at h
    rw [List.getElem?_eq_none (by omega)]
    rfl

theorem start_eq : bits Start = initial := by
  funext i
  rw [active_eq]
  cases i <;> rfl

theorem contains_eq (s : List Bool) (x : Byte) :
    Contains s x.val = s[x.val]?.getD false := by
  unfold Contains
  rw [decide_eq_true (by omega), Bool.true_and]
  exact active_eq _ _

def multiplier : Regexp_Syntax.Multiplier → Glushkov.Multiplier
  | .Once' => .once
  | .Maybe' => .maybe
  | .Star' => .star
  | .Plus' => .plus

def decode (t : Token) : Symbol Byte :=
  match t.Op' with
  | .Letter' => .letter (fun x => t.Bytes'[x.val]?.getD false) (multiplier t.Repeat')
  | .Open' => .opening
  | .Bar' => .bar
  | .Close' => .close (multiplier t.Repeat')

variable (ts : List Token) (a : List Bool)

theorem test_eq (x : Byte) (i : Nat) :
    Test ts x.val i = testLetter (ts.map decode) i x := by
  cases i with
  | zero => simp [Test, testLetter]
  | succ i =>
    unfold Test
    split
    · rename_i h
      simp at h
      have hi : i < ts.length := by omega
      rw [testLetter, List.getElem?_eq_getElem (by simpa using hi), List.getElem_map]
      have idx : ((↑(i+1 : Nat) : Int) - 1).toNat = i := by omega
      change (let t := ts[((↑(i+1 : Nat) : Int) - 1).toNat]'(by omega)
              t.Op' == .Letter' && Contains t.Bytes' x.val) = _
      simp only [idx, contains_eq, decode]
      cases op : ts[i].Op' <;> rfl
    · rename_i h
      simp at h
      rw [testLetter, List.getElem?_eq_none (by simp; omega)]

def input (w : List Byte) : List Int := w.map fun x => (x.val : Int)

/-- The traversal projects onto a single position, using the sequence as
its incoming frontier. The SPARK equation supplies both the input read
and the decision at this position. -/
def step (text : List Int) (k i : Nat) : Bool :=
  Next_At ts a (interpret (Regexp_Effects.ops (bits a) i) (ts.map decode))
    text (k + 1 : Nat) i

theorem step_eq (w : List Byte) (k i : Nat) (hk : k < w.length) :
    step ts a (input w) k i =
      (interpret syntaxOps (ts.map decode)).advance
        (testLetter (ts.map decode)) (bits a) w[k] i := by
  rw [← Regexp_Effects.advance_eq]
  unfold step Next_At
  rw [dite_eq_left (by simp [input]; omega)]
  have idx : ((↑(k+1 : Nat) : Int) - 1).toNat = k := by omega
  change Next_Bit ts a _ ((input w)[((↑(k+1 : Nat) : Int) - 1).toNat]'(by
    simp only [input, List.length_map, idx]; exact hk)) _ = _
  simp only [idx, input, List.getElem_map, Next_Bit, test_eq]
  rfl

-- Include position zero, but omit all trailing machine-word padding.
def move (text : List Int) (k : Nat) : List Bool :=
  List.ofFn fun i : Fin (ts.length + 1) => step ts a text k i.val

theorem move_eq (w : List Byte) (k : Nat) (hk : k < w.length) :
    bits (move ts a (input w) k) =
      (interpret syntaxOps (ts.map decode)).advance
        (testLetter (ts.map decode)) (bits a) w[k] := by
  funext i
  rw [active_eq]
  by_cases hi : i < ts.length + 1
  · rw [List.getElem?_eq_getElem (by simpa [move] using hi)]
    simp only [move, List.getElem_ofFn]
    exact step_eq ts a w k i hk
  · have past : (ts.map decode).length < i := by simp; omega
    rw [List.getElem?_eq_none (by simp [move]; omega)]
    simp [Expr.advance, Effect.advance, test_past_end past]

def run (text : List Int) (n : Nat) : List Bool :=
  (List.range n).foldl (fun row k => move ts row text k) Start

/-- At every prefix, including the empty one, all positions agree. -/
theorem run_eq (w : List Byte) (n : Nat) (hn : n ≤ w.length) :
    bits (run ts (input w) n) =
      unpack (reached (ts.map decode) (w.take n)) := by
  induction n with
  | zero =>
    rw [List.take_zero]
    exact start_eq.trans (unpack_start _).symm
  | succ n ih =>
    rw [reached_succ _ _ n hn, unpack_move, run, List.range_succ, List.foldl_append]
    change bits (move ts (run ts (input w) n) (input w) n) = _
    rw [move_eq _ _ _ _ hn, ih (by omega)]

def language (text : List Int) : Bool :=
  let row := run ts text text.length
  Accepting ts row (interpret (Regexp_Effects.ops (bits row) 0) (ts.map decode))

theorem language_eq (w : List Byte) :
    language ts (input w) = Glushkov.language (ts.map decode) w := by
  have len : (input w).length = w.length := List.length_map _
  have last := run_eq ts w w.length (by omega)
  rw [List.take_length] at last
  have zero (row : List Bool) : Active row 0 = bits row 0 := rfl
  simp only [language, len, Accepting, zero]
  simp only [last, (Regexp_Effects.respects _ _).interpret, Regexp_Effects.observe,
    Regexp_Effects.Final, Glushkov.language, accepting, project_word, Effect.word]
  apply Bool.eq_iff_iff.mpr
  simp [unpack_zero, List.isEmpty_iff]

theorem language_correct (w : List Byte) :
    language ts (input w) ↔ ts = [] ∨
      interpret (languageOps (testLetter (ts.map decode))) (ts.map decode) w := by
  rw [language_eq, Glushkov.language_correct]
  simp

end Ada.Regexp_Sequences
