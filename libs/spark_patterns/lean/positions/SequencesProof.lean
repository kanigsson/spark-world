import EffectsProof
import Packed
import Ada

/-! Compare the SPARK traversal and prefix recurrence to the independent
Lean interpretation, starting from the same tokens and input bytes. -/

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

def fragment {i : Nat} (r : Result Regexp_Effects.Effect i) : Fragment :=
  ⟨r.value, r.through⟩

/-- The sequence traversal returns the same effect and consumed offset, even
for unbalanced tokens and arbitrary incoming frontiers. -/
theorem denotation_eq (j i : Nat) (s t : Regexp_Effects.Effect) :
    Denotation ts a j i s t =
      fragment (denote (Regexp_Effects.ops (bits a) j) (ts.map decode) i s t) := by
  let alg := Regexp_Effects.ops (bits a) j
  rw [Denotation, denote]
  by_cases h : i < ts.length
  · rw [dite_eq_right (by simp; omega), dite_eq_left (by simpa using h)]
    extract_lets next tok
    have read : tok = ts[i] := by
      change ts[((i : Int) + 1 - 1).toNat]'(by omega) = ts[i]
      simp
    rw [read]
    simp only [List.getElem_map, decode, next]
    cases op : ts[i].Op' with
    | Letter' =>
      have here : decide ((j : Int) = i + 1) = (j == i + 1) := by
        apply Bool.eq_iff_iff.mpr
        simp
        omega
      rw [here]
      have later := denotation_eq j (i + 1) s
        (alg.join t (alg.multiply (alg.leaf (i + 1)) (multiplier ts[i].Repeat')))
      cases q : ts[i].Repeat' <;> rw [q] at later <;> exact later
    | Bar' => exact denotation_eq j (i + 1) (alg.choose s t) alg.eps
    | Close' => cases ts[i].Repeat' <;> rfl
    | Open' =>
      let child := denote alg (ts.map decode) (i + 1) alg.zero alg.eps
      let r := Denotation ts a j (i + 1 : Nat) Regexp_Effects.None Regexp_Effects.Epsilon
      have inner : r = fragment child := denotation_eq j (i + 1) alg.zero alg.eps
      -- The child has consumed at least the opening token. The lower
      -- bound used for termination therefore leaves its offset intact.
      have progress : max ((i : Int) + 1) r.Through' = child.through := by
        rw [inner]
        dsimp only [fragment]
        exact Int.max_eq_right (by have := child.advanced; omega)
      change Denotation ts a j (max ((i : Int) + 1) r.Through') s (alg.join t r.Value') = _
      rw [progress, inner]
      exact denotation_eq j child.through s (alg.join t child.value)
  · rw [dite_eq_left (by simp; omega), dite_eq_right (by simpa using h)]
    rfl
termination_by ts.length - i
decreasing_by all_goals first | omega | exact Nat.sub_lt_sub_left h child.advanced

theorem project_eq (j : Nat) :
    Project ts a j = interpret (Regexp_Effects.ops (bits a) j) (ts.map decode) := by
  unfold Project
  rw [show (0 : Int) = ↑(0 : Nat) from rfl, denotation_eq]
  rfl

theorem step_eq (w : List Byte) (k i : Nat) (hk : k < w.length) :
    Next_At ts a (Project ts a i) (input w) (k + 1 : Nat) i =
      (interpret syntaxOps (ts.map decode)).advance
        (testLetter (ts.map decode)) (bits a) w[k] i := by
  rw [← Regexp_Effects.advance_eq, project_eq]
  unfold Next_At
  rw [dite_eq_left (by simp [input]; omega)]
  have idx : ((↑(k+1 : Nat) : Int) - 1).toNat = k := by omega
  change Next_Bit ts a _ ((input w)[((↑(k+1 : Nat) : Int) - 1).toNat]'(by
    simp only [input, List.length_map, idx]; exact hk)) _ = _
  simp only [idx, input, List.getElem_map, Next_Bit, test_eq]
  rfl

/-- Exactly positions 0 through n, including the now inactive start bit. -/
theorem build_row_eq (w : List Byte) (k n : Nat) (hk : k < w.length) :
    Build_Row ts a (input w) (k + 1 : Nat) n =
      List.ofFn fun i : Fin (n + 1) =>
        (interpret syntaxOps (ts.map decode)).advance
          (testLetter (ts.map decode)) (bits a) w[k] i.val := by
  induction n with
  | zero =>
    rw [Build_Row, dite_eq_left (by simp), List.ofFn_succ]
    simp [Expr.advance, Effect.advance, testLetter]
  | succ n ih =>
    rw [Build_Row, dite_eq_right (by simp), List.ofFn_succ_last,
      show (↑(n + 1 : Nat) : Int) - 1 = n by omega, ih, step_eq ts a w k (n + 1) hk]
    rfl

theorem move_eq (w : List Byte) (k : Nat) (hk : k < w.length) :
    bits (Build_Row ts a (input w) (k + 1 : Nat) ts.length) =
      (interpret syntaxOps (ts.map decode)).advance
        (testLetter (ts.map decode)) (bits a) w[k] := by
  funext i
  rw [active_eq, build_row_eq ts a w k _ hk]
  by_cases hi : i < ts.length + 1
  · rw [List.getElem?_eq_getElem (by simpa using hi), List.getElem_ofFn]
    rfl
  · have past : (ts.map decode).length < i := by simp; omega
    rw [List.getElem?_eq_none (by simp; omega)]
    simp [Expr.advance, Effect.advance, test_past_end past]

theorem reached_outside (text : List Int) (n : Int) (h : n < 0 ∨ (text.length : Int) < n) :
    Reached ts text n = [] := by
  rw [Reached, dite_eq_left (by simp; omega)]

/-- At every prefix, including the empty one, all positions agree. -/
theorem reached_eq (w : List Byte) (n : Nat) (hn : n ≤ w.length) :
    bits (Reached ts (input w) n) =
      unpack (reached (ts.map decode) (w.take n)) := by
  induction n with
  | zero =>
    rw [List.take_zero, Reached, dite_eq_right (by simp), dite_eq_left (by simp)]
    exact start_eq.trans (unpack_start _).symm
  | succ n ih =>
    rw [reached_succ _ _ n hn, unpack_move, Reached, dite_eq_right (by simp [input]; omega),
      dite_eq_right (by simp; omega), show (↑(n + 1 : Nat) : Int) - 1 = n by omega,
      Int.ofNat_eq_natCast, move_eq _ _ _ _ hn, ih (by omega)]

theorem language_eq (w : List Byte) :
    Language ts (input w) = Glushkov.language (ts.map decode) w := by
  have len : (input w).length = w.length := List.length_map _
  have last := reached_eq ts w w.length (by omega)
  rw [List.take_length] at last
  have zero (row : List Bool) : Active row 0 = bits row 0 := rfl
  have proj (row : List Bool) : Project ts row 0 =
      interpret (Regexp_Effects.ops (bits row) 0) (ts.map decode) := project_eq ts row 0
  simp only [Language, len, Accepting, zero, proj, Int.ofNat_eq_natCast]
  simp only [last, (Regexp_Effects.respects _ _).interpret, Regexp_Effects.observe,
    Regexp_Effects.Final, Glushkov.language, accepting, project_word, Effect.word]
  apply Bool.eq_iff_iff.mpr
  simp [unpack_zero, List.isEmpty_iff]

theorem language_correct (w : List Byte) :
    Language ts (input w) ↔ ts = [] ∨
      interpret (languageOps (testLetter (ts.map decode))) (ts.map decode) w := by
  rw [language_eq, Glushkov.language_correct]
  simp

end Ada.Regexp_Sequences
