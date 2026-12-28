import Generated
import Packed

/-! From bounded, one-based SPARK equations to the independent language
proof. A machine effect retains only the 64 observable bits of each set. -/
namespace Ada
open Glushkov

def Multiplier.native : Ada.Multiplier → Glushkov.Multiplier
  | .Once => .once
  | .Maybe => .maybe
  | .Star => .star
  | .Plus => .plus

def Symbol.native (s : Ada.Symbol) : Glushkov.Symbol Byte :=
  match s.Op with
  | .Letter => .letter s.Bytes s.Repeat.native
  | .Open => .opening
  | .Bar => .bar
  | .Close => .close s.Repeat.native

def Symbols.native (c : Symbols) := c.data.map Symbol.native

@[simp] theorem native_length (c : Symbols) : c.native.length = c.data.length :=
  List.length_map _

def restrict (x : Glushkov.Effect) : Ada.Effect :=
  ⟨x.nullable, fun i => x.first i.val, x.markedLast, fun i => x.targets i.val⟩

theorem choose_eq (x y : Glushkov.Effect) :
    Choose (restrict x) (restrict y) = restrict (x.alt y) := rfl

theorem join_eq (x y : Glushkov.Effect) :
    Join (restrict x) (restrict y) = restrict (x.cat y) := by
  cases x with
  | mk n _ m _ => cases n <;> cases m <;>
      simp [Join, restrict, Glushkov.Effect.cat, unionIf] <;>
      (try constructor) <;> funext i <;> simp [maskOr, Zero]

theorem multiply_eq (x : Glushkov.Effect) (q : Ada.Multiplier) (a : Bits) (b : Nat) :
    Multiply (restrict x) q = restrict ((wordOps a b).multiply x q.native) := by
  cases x with
  | mk n _ m _ => cases q <;> cases m <;>
      simp [Multiply, restrict, Multiplier.native, wordOps, Glushkov.Effect.loop,
        Glushkov.Effect.opt, unionIf] <;> rfl

variable (c : Symbols) (a : Frontier (c.data.length / 64))

def view : Row c.native.length :=
  fun b => a ⟨b.val, by simpa using b.isLt⟩

theorem leaf_eq (i b : Nat) (h hb hl ha) :
    Leaf i a b h hb hl ha = restrict ((wordOps (unpack (view c a)) b).leaf i) := by
  have idx : i / 64 < c.native.length / 64 + 1 := by rw [native_length]; omega
  simp only [Leaf, restrict, wordOps, position, unpack, idx, ↓reduceDIte, view]
  have eq : ∀ n : Nat, decide (n = i) = (n == i) := by intro n; apply Bool.eq_iff_iff.mpr; simp
  simp only [eq]
  rfl

def agrees {i n} (x : Fragment i n) (y : Result Glushkov.Effect i) :=
  x.Value = restrict y.value ∧ x.Through = y.through

theorem denotation_eq (b : Nat) (hb : b ≤ c.data.length / 64)
    (i : Nat) (hi : i ≤ c.data.length) (s t : Glushkov.Effect) :
    agrees (Denotation c a b i (restrict s) (restrict t) hb hi)
      (denote (wordOps (unpack (view c a)) b) c.native i s t) := by
  let alg := wordOps (unpack (view c a)) b
  rw [Denotation, denote]
  by_cases h : i = c.data.length
  · simp only [h, ↓reduceDIte, native_length, Nat.lt_irrefl, agrees, choose_eq]
    exact ⟨rfl, trivial⟩
  have next : i+1 ≤ c.data.length := by omega
  have hn : i < c.native.length := by rw [native_length]; omega
  have at_i : c.native[i] = c.data[i].native := by simp [Symbols.native]
  simp only [h, hn, ↓reduceDIte, at_i, Symbols.get, positive, add, Nat.add_sub_cancel,
    Symbol.native]
  cases op : c.data[i].Op with
  | Letter =>
    simp only [leaf_eq, multiply_eq _ _ (unpack (view c a)) b, join_eq]
    exact denotation_eq b hb (i+1) next s (alg.join t (alg.multiply (alg.leaf (i+1))
      c.data[i].Repeat.native))
  | Close =>
    simp only [choose_eq, multiply_eq _ _ (unpack (view c a)) b]
    exact ⟨rfl, rfl⟩
  | Bar =>
    rw [choose_eq]
    exact denotation_eq b hb (i+1) next (alg.choose s t) alg.eps
  | Open =>
    let child := Denotation c a b (i+1) None Epsilon hb next
    let inner := denote alg c.native (i+1) alg.zero alg.eps
    have eq : agrees child inner := denotation_eq b hb (i+1) next alg.zero alg.eps
    have later := denotation_eq b hb child.Through child.bounds.2 s (alg.join t inner.value)
    change agrees (Fragment.widen (Denotation c a b child.Through (restrict s)
      (Join (restrict t) child.Value) hb child.bounds.2) _) _
    rw [eq.1, join_eq]
    unfold agrees at later ⊢
    simp only [Fragment.widen, Result.widen]
    rw [← eq.2]
    exact later
termination_by c.data.length - i
decreasing_by all_goals first | omega | exact Nat.sub_lt_sub_left (by omega) child.bounds.1

theorem project_eq (b : Chunk c.native.length) :
    Project c a b.val (by simpa [Nat.lt_succ_iff] using b.isLt) =
      restrict (project c.native (view c a) b) := by
  exact (denotation_eq c a b.val (by simpa [Nat.lt_succ_iff] using b.isLt)
    0 (by omega) Glushkov.Effect.zero Glushkov.Effect.eps).1

private theorem test_eq (x : Byte) (i : Nat) :
    (if h : 1 ≤ i ∧ i ≤ c.data.length then
       if (c.get i h).Op = .Letter then (c.get i h).Bytes x else false
     else false) = testLetter c.native i x := by
  cases i with
  | zero => simp [testLetter]
  | succ i =>
    by_cases h : i < c.data.length
    · have hi : i < c.native.length := by simpa using h
      rw [dite_eq_left (by omega), testLetter, List.getElem?_eq_getElem hi]
      simp only [Symbols.native, List.getElem_map, Symbols.get, Nat.add_sub_cancel, Symbol.native]
      cases op : c.data[i].Op <;> rfl
    · have hi : c.native.length ≤ i := by rw [native_length]; omega
      rw [dite_eq_right (by omega), testLetter, List.getElem?_eq_none hi]

theorem letters_eq (x : Byte) (b j : Nat) (hb hj) :
    Letters c x b hb ⟨j,hj⟩ = testLetter c.native (position b j) x :=
  test_eq c x (position b j)

theorem move_eq (x : Byte) :
    view c (Move c a x) = move c.native (view c a) x := by
  funext b j
  unfold Move Delta_Word Intersect maskAnd move
  change (Eligible (Project c a b.val _) _ j && Letters c x b.val _ j) = _
  rw [project_eq, letters_eq]
  unfold Eligible restrict unionIf
  have z : a ⟨0, by omega⟩ ⟨0, by omega⟩ = view c a 0 0 := rfl
  rw [z]
  split <;> simp_all [maskOr]

theorem start_eq : view c (Start c) = start c.native.length := by
  funext b j
  apply Bool.eq_iff_iff.mpr
  simp [view, Start, start]
  split <;> simp_all [Zero, Initial_Mask]

theorem reached_eq (t : Text) (n : Nat) (h : n ≤ t.data.length) :
    view c (Reached c t n h) = reached c.native (t.data.take n) := by
  induction n with
  | zero =>
    rw [Reached]
    simp only [↓reduceDIte, List.take_zero, start_eq]
    rfl
  | succ n ih =>
    rw [Reached, reached_succ _ _ n (by omega)]
    simp only [Nat.succ_ne_zero, ↓reduceDIte, sub, Nat.add_sub_cancel,
      Text.get, Text.originAt, add, Nat.add_sub_cancel_left]
    rw [move_eq]
    exact congrArg (fun v => move c.native v t.data[n]) (ih (by omega))

theorem accepting_eq :
    Accepting c a = accepting c.native (view c a) := by
  unfold Accepting accepting
  have eq := project_eq c a 0
  simp only [Fin.val_zero] at eq
  split
  · rename_i h
    have hn : c.native = [] := List.eq_nil_of_length_eq_zero (by simpa using h)
    simp [hn]
  rename_i h
  have hn : c.native.isEmpty = false := by simp [Symbols.native]; intro e; simp [e] at h
  dsimp only
  rw [eq, hn]
  rfl

theorem language_eq (t : Text) :
    Language c t = language c.native t.data := by
  rw [Language, accepting_eq, reached_eq, List.take_length]
  rfl

theorem language_correct (t : Text) :
    Language c t ↔ c.native = [] ∨ interpret (languageOps (testLetter c.native)) c.native t.data := by
  rw [language_eq, Glushkov.language_correct]

end Ada
