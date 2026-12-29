import Generated
import SequencesProof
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
  | .Letter => .letter (Contains s.Bytes) s.Repeat.native
  | .Open => .opening
  | .Bar => .bar
  | .Close => .close s.Repeat.native

def Arr.native (c : Symbols) := c.data.map Symbol.native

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
      (try constructor) <;> funext i <;> simp [arrayOr, Zero]

theorem multiply_eq (x : Glushkov.Effect) (q : Ada.Multiplier) (a : Bits) (b : Nat) :
    Multiply (restrict x) q = restrict ((wordOps a b).multiply x q.native) := by
  cases x with
  | mk n _ m _ => cases q <;> cases m <;>
      simp [Multiply, restrict, Multiplier.native, wordOps, Glushkov.Effect.loop,
        Glushkov.Effect.opt, unionIf] <;> rfl

variable (c : Symbols) (a : Frontier) (fit : Fits c a = true)

theorem shape (h : Fits c a = true) :
    c.first = 1 ∧ a.first = 0 ∧ a.last = ↑(c.data.length / 64) := by
  simpa [Fits, and_assoc] using h

theorem chunk_bounds (b : Nat) (hb : b ≤ c.data.length / 64) :
    0 ≤ b ∧ b ≤ 33554431 := by
  have := c.info
  omega

include fit in
theorem in_row (b : Nat) (hb : b ≤ c.data.length / 64) :
    a.first ≤ ↑b ∧ (↑b : Int) ≤ a.last := by
  have := shape c a fit
  omega

def view : Row c.native.length :=
  fun b => a.get b.val (in_row c a fit _ (by simpa [Nat.lt_succ_iff] using b.isLt))

theorem leaf_eq (i b : Nat) (h hb ha) :
    Leaf i a b h hb ha = restrict ((wordOps (unpack (view c a fit)) b).leaf i) := by
  have idx : i / 64 < c.native.length / 64 + 1 := by rw [native_length]; have := shape c a fit; omega
  simp only [Leaf, restrict, wordOps, position, unpack, idx, ↓reduceDIte, view]
  have eq : ∀ n : Nat, decide (n = i) = (n == i) := by intro n; apply Bool.eq_iff_iff.mpr; simp
  simp only [eq]
  rfl

def agrees {i} (x : Fragment) (y : Result Glushkov.Effect i) :=
  x.Value = restrict y.value ∧ x.Through.val = y.through

theorem denotation_eq (b : Nat) (hb : b ≤ c.data.length / 64)
    (i : Nat) (hi : i ≤ c.data.length) (s t : Glushkov.Effect) :
    agrees (Denotation c a b i (restrict s) (restrict t) (chunk_bounds c b hb)
      (by have := c.info; omega) ⟨fit, in_row c a fit _ hb, hi⟩).val
      (denote (wordOps (unpack (view c a fit)) b) c.native i s t) := by
  let alg := wordOps (unpack (view c a fit)) b
  rw [Denotation, denote]
  by_cases h : i = c.data.length
  · simp only [h, ↓reduceDIte, native_length, Nat.lt_irrefl, agrees, choose_eq]
    exact ⟨rfl, trivial⟩
  have next : i+1 ≤ c.data.length := by omega
  have hn : i < c.native.length := by rw [native_length]; omega
  have at_i : c.native[i] = c.data[i].native := by simp [Arr.native]
  have hc := (shape c a fit).1
  simp only [h, hn, ↓reduceDIte, at_i, Arr.get, hc, checked, add, Int.toNat_one, Nat.add_sub_cancel,
    Symbol.native]
  cases op : c.data[i].Op with
  | Letter =>
    simp only [leaf_eq c a fit, multiply_eq _ _ (unpack (view c a fit)) b, join_eq]
    exact denotation_eq b hb (i+1) next s (alg.join t (alg.multiply (alg.leaf (i+1))
      c.data[i].Repeat.native))
  | Close =>
    simp only [choose_eq, multiply_eq _ _ (unpack (view c a fit)) b]
    exact ⟨rfl, rfl⟩
  | Bar =>
    rw [choose_eq]
    exact denotation_eq b hb (i+1) next (alg.choose s t) alg.eps
  | Open =>
    let child := Denotation c a b (i+1) None Epsilon (chunk_bounds c b hb)
      (by have := c.info; omega) ⟨fit, in_row c a fit _ hb, next⟩
    let inner := denote alg c.native (i+1) alg.zero alg.eps
    have eq : agrees child.val inner := denotation_eq b hb (i+1) next alg.zero alg.eps
    have later := denotation_eq b hb child.val.Through.val child.property.2 s (alg.join t inner.value)
    change agrees (Denotation c a b child.val.Through.val (restrict s)
      (Join (restrict t) child.val.Value) (chunk_bounds c b hb)
      (by have := c.info; have := child.property; omega) ⟨fit, in_row c a fit _ hb, child.property.2⟩).val _
    rw [eq.1, join_eq]
    unfold agrees at later ⊢
    simp only [Result.widen]
    rw [← eq.2]
    exact later
termination_by c.data.length - i
decreasing_by all_goals first | omega | exact Nat.sub_lt_sub_left (by omega) child.property.1

theorem project_eq (b : Glushkov.Chunk c.native.length) :
    Project c a b.val (chunk_bounds c _ (by simpa [Nat.lt_succ_iff] using b.isLt))
      fit (in_row c a fit _ (by simpa [Nat.lt_succ_iff] using b.isLt)) =
      restrict (project c.native (view c a fit) b) := by
  simp only [Project, Group]
  rw [show None = restrict Glushkov.Effect.zero from rfl,
      show Epsilon = restrict Glushkov.Effect.eps from rfl]
  exact (denotation_eq c a fit b.val (by simpa [Nat.lt_succ_iff] using b.isLt)
    0 (by omega) Glushkov.Effect.zero Glushkov.Effect.eps).1

/-- Compare the two exports at every position, even for an unreachable frontier. -/
theorem project_pointwise (b : Glushkov.Chunk c.native.length) (j : Glushkov.Bit) :
    let r := Project c a b.val (chunk_bounds c _ (by simpa [Nat.lt_succ_iff] using b.isLt))
      fit (in_row c a fit _ (by simpa [Nat.lt_succ_iff] using b.isLt))
    (⟨r.Nullable, r.First j, r.Marked_Last, r.Targets j⟩ : Regexp_Effects.Effect) =
      interpret (Regexp_Effects.ops (unpack (view c a fit)) (position b.val j.val)) c.native := by
  simp only [project_eq, project_word, (Regexp_Effects.respects _ _).interpret]
  rfl

private theorem test_eq (hc : c.first = 1) (x : Byte) (i : Nat) :
    (if h : c.first ≤ ↑i ∧ (↑i : Int) ≤ c.last then
       if (c.get i h).Op = .Letter then Contains (c.get i h).Bytes x else false
     else false) = testLetter c.native i x := by
  have size := c.info
  cases i with
  | zero => rw [dite_eq_right (by omega)]; rfl
  | succ i =>
    by_cases h : i < c.data.length
    · have hi : i < c.native.length := by simpa using h
      rw [dite_eq_left (by omega), testLetter, List.getElem?_eq_getElem hi]
      simp only [Arr.native, List.getElem_map, Arr.get, hc, Int.toNat_one,
        Nat.add_sub_cancel, Symbol.native]
      cases op : c.data[i].Op <;> rfl
    · have hi : c.native.length ≤ i := by rw [native_length]; omega
      rw [dite_eq_right (by omega), testLetter, List.getElem?_eq_none hi]

theorem letters_eq (hc : c.first = 1) (x : Byte) (b j : Nat) (hb hj) :
    Letters c x b hb ⟨j,hj⟩ = testLetter c.native (position b j) x :=
  test_eq c hc x (position b j)

theorem move_eq (x : Byte) :
    view c (Move c a x fit).val (Move c a x fit).property =
      move c.native (view c a fit) x := by
  funext b j
  unfold view
  simp only [Move]
  rw [Arr.get_build (p := in_row c _ (Move c a x fit).property b.val
    (by simpa [Nat.lt_succ_iff] using b.isLt))]
  simp only [Delta_Word, Intersect, arrayAnd]
  change (Eligible (Project c a b.val _ fit _) _ j && Letters c x b.val _ j) = _
  rw [project_eq, letters_eq c (shape c a fit).1]
  unfold Eligible restrict move unionIf
  have z : a.get 0 (in_row c a fit 0 (by omega)) ⟨0, by omega⟩ = view c a fit 0 0 := rfl
  rw [z]
  split <;> simp_all [arrayOr, view] <;> rfl

theorem start_eq (hc : c.first = 1) :
    view c (Start c hc).val (Start c hc).property = start c.native.length := by
  funext b j
  apply Bool.eq_iff_iff.mpr
  simp only [view, Start]
  rw [Arr.get_build (p := in_row c _ (Start c hc).property b.val
    (by simpa [Nat.lt_succ_iff] using b.isLt))]
  simp [start]
  split <;> simp_all [Zero, Initial_Mask]

theorem reached_eq (t : Text) (n : Nat) (hn h) :
    view c (Reached c t n hn h).val (Reached c t n hn h).property =
      reached c.native (t.data.take n) := by
  induction n with
  | zero =>
    rw [Reached]
    rw [dite_eq_left rfl, List.take_zero, start_eq]
    rfl
  | succ n ih =>
    rw [Reached, reached_succ _ _ n (by omega)]
    rw [dite_eq_right (Nat.succ_ne_zero n), move_eq]
    simp only [sub, Nat.add_sub_cancel, Arr.get, natBound, add, Nat.add_sub_cancel_left]
    exact congrArg (fun v => move c.native v t.data[n]) (ih (by omega) (by omega))

theorem accepting_eq :
    Accepting c a fit = accepting c.native (view c a fit) := by
  unfold Accepting accepting
  have eq := project_eq c a fit 0
  simp only [Fin.val_zero] at eq
  split
  · rename_i h
    have hn : c.native = [] := List.eq_nil_of_length_eq_zero (by simpa using h)
    simp [hn]
  rename_i h
  have hn : c.native.isEmpty = false := by simp [Arr.native]; intro e; simp [e] at h
  dsimp only
  rw [eq, hn]
  rfl

theorem language_eq (t : Text) (hc : c.first = 1) :
    Language c t hc = language c.native t.data := by
  simp only [Language, accepting_eq, reached_eq, List.take_length]
  rfl

theorem language_correct (t : Text) (hc : c.first = 1) :
    Language c t hc ↔ c.native = [] ∨ interpret (languageOps (testLetter c.native)) c.native t.data := by
  rw [language_eq, Glushkov.language_correct]

theorem language_pointwise (t : Text) (hc : c.first = 1) :
    Language c t hc = Regexp_Effects.language c.native t.data := by
  apply Bool.eq_iff_iff.mpr
  rw [language_correct, Regexp_Effects.language_correct]

-- Expand the actual packed byte predicate at all 256 byte values. The
-- sequence model gets the token kind and multiplier from the source.
def Symbol.token (s : Ada.Symbol) : Regexp_Sequences.Token :=
  ⟨match s.Op with
    | .Letter => .Letter'
    | .Open => .Open'
    | .Bar => .Bar'
    | .Close => .Close',
   match s.Repeat with
    | .Once => .Once'
    | .Maybe => .Maybe'
    | .Star => .Star'
    | .Plus => .Plus',
   List.ofFn (Contains s.Bytes)⟩

theorem decode_token (s : Ada.Symbol) : Regexp_Sequences.decode s.token = s.native := by
  have bytes : (fun x : Byte =>
      (List.ofFn (Contains s.Bytes))[x.val]?.getD false) = Contains s.Bytes := by
    funext x
    rw [List.getElem?_eq_getElem (by rw [List.length_ofFn]; exact x.isLt), List.getElem_ofFn]
    rfl
  simp only [Symbol.token, Regexp_Sequences.decode, bytes, Symbol.native]
  cases s.Op <;> cases s.Repeat <;> rfl

theorem decode_code : (c.data.map Symbol.token).map Regexp_Sequences.decode = c.native := by
  simp [Arr.native, List.map_map, Function.comp_def, decode_token]

/-- The sequence view agrees at every bit of every packed row, including
the initial bit, padding and the bit at each chunk boundary. -/
theorem reached_sequences (t : Text) (n : Nat) (hn h) :
    Regexp_Sequences.bits (Regexp_Sequences.Reached (c.data.map Symbol.token)
      (Regexp_Sequences.input t.data) n) =
    unpack (view c (Reached c t n hn h).val (Reached c t n hn h).property) := by
  rw [Regexp_Sequences.reached_eq _ _ _ h.2, decode_code, reached_eq]

theorem language_sequences (t : Text) (hc : c.first = 1) :
    Language c t hc = Regexp_Sequences.Language (c.data.map Symbol.token)
      (Regexp_Sequences.input t.data) := by
  rw [language_eq, Regexp_Sequences.language_eq, decode_code]

private theorem move_congr (x : Byte) (a' : Frontier) (fit' : Fits c a' = true)
    (equal : a = a') : (Move c a x fit).val = (Move c a' x fit').val := by
  subst a'
  rfl

theorem lemma_step : Lemma_Step := by
  intro code text n row pos fits size same
  simp only [Regexp_Positions_Same] at same ⊢
  conv => rhs; rw [Reached]
  simp only [show n ≠ 0 by omega, ↓reduceDIte]
  exact move_congr _ _ _ _ _ _ same

end Ada
