import Segments

/-! Lifting the token traversal to half-open bytecode intervals. The
decoder is constrained only at offsets for emitted instructions. -/

namespace Regpat.Segments

variable {xs ys : Code} {decode : Nat → Token} {base : Nat}

theorem prefix_lt (left : Code) (t : Token) (right : Code) :
    bytes left < bytes (left ++ t :: right) := by
  rw [bytes_append, bytes]
  have := t.positive
  omega

/-- Two prefix sums of the same token stream can agree only at the same
boundary. In particular there is only one token at any actual start. -/
theorem prefix_unique {a b u v : Code}
    (same : a ++ u = b ++ v) (offset : bytes a = bytes b) : a = b ∧ u = v := by
  induction a generalizing b with
  | nil =>
    cases b with
    | nil => exact ⟨rfl, same⟩
    | cons t ts =>
      have := t.positive
      simp only [bytes] at offset
      omega
  | cons t ts ih =>
    cases b with
    | nil =>
      have := t.positive
      simp only [bytes] at offset
      omega
    | cons w ws =>
      obtain ⟨rfl, tail⟩ := List.cons.inj same
      obtain ⟨rfl, eq⟩ := ih tail (by simpa [bytes] using offset)
      exact ⟨rfl, eq⟩

/-- Abstract the pointwise guarantee of Compiler.Lemma_Token. -/
def Encoded (decode : Nat → Token) (base : Nat) (xs : Code) : Prop :=
  ∀ left t right, xs = left ++ t :: right → decode (base + bytes left) = t

theorem Encoded.slice (left middle right : Code)
    (whole : Encoded decode base (left ++ middle ++ right)) :
    Encoded decode (base + bytes left) middle := by
  rintro before t after rfl
  rw [Nat.add_assoc, ← bytes_append]
  exact whole (left ++ before) t (after ++ right) (by simp)

def next (pc stop : Nat) (t : Token) : Nat := min stop (pc + t.cost)

def delimiter (decode : Nat → Token) (stop : Nat) (mode : Target) (pc depth : Nat) : Nat :=
  if pc < stop then
    let t := decode pc
    if delimits t.kind depth mode then pc
    else delimiter decode stop mode (next pc stop t) (nesting t.kind depth)
  else stop
termination_by stop - pc
decreasing_by
  have := (decode pc).positive
  unfold next
  omega

/-- The clamp in Next does not truncate an instruction in a complete
encoded interval. Delimiter therefore reaches the same byte as find. -/
theorem Encoded.delimiter_eq (enc : Encoded decode base xs) (mode : Target) (depth : Nat) :
    delimiter decode (base + bytes xs) mode base depth = base + find mode depth xs := by
  induction xs generalizing base depth with
  | nil => rw [delimiter]; simp [bytes, find]
  | cons t ts ih =>
    have head : decode base = t := by simpa [bytes] using enc [] t ts rfl
    have tail : Encoded decode (base + t.cost) ts := by
      intro before x after eq
      rw [Nat.add_assoc, ← bytes]
      exact enc (t :: before) x after (by simp [eq])
    have within : base < base + bytes (t :: ts) := by
      have := t.positive
      rw [bytes]
      omega
    rw [delimiter, ite_eq_left within]
    simp only [head, find, next, bytes, ← Nat.add_assoc,
               Nat.min_eq_right (Nat.le_add_right _ _)]
    split
    · simp
    · rw [ih tail, Nat.add_assoc]

/-- At a delimiter justified by the structural split, the decoder reads
that very token. The next bytecode interval begins just past its cost. -/
theorem decoded_split {t : Token} {mode : Target}
    (enc : Encoded decode base (xs ++ t :: ys))
    (split : find mode 0 (xs ++ t :: ys) = bytes xs) :
    let stop := base + bytes (xs ++ t :: ys)
    let pc := delimiter decode stop mode base 0
    pc = base + bytes xs ∧ pc < stop ∧ decode pc = t ∧
      next pc stop (decode pc) = base + bytes (xs ++ [t]) := by
  dsimp only
  rw [enc.delimiter_eq, split, enc xs t ys rfl]
  have := prefix_lt xs t ys
  simp [next, bytes_append, bytes] at *
  omega

/-- Rules.Alternatives can skip the delimiter search when the compiler
saw no bars. It advances by one byte over the first top-level bar. -/
theorem alternative_cut {enabled : Bool} {h : Nat}
    (enc : Encoded decode base xs) (g : Grammar xs h)
    (bars : ∀ t ∈ xs, t.kind = .bar → enabled = true ∧ t.cost = 1) :
    let stop := base + bytes xs
    let cut := if enabled ∧ base < stop then delimiter decode stop .alternative base 0 else stop
    (Branch xs h ∧ cut = stop) ∨
      ∃ left b right j k, xs = left ++ b :: right ∧ b.kind = .bar ∧
        Branch left j ∧ Grammar right k ∧ h = max j k ∧
        cut = base + bytes left ∧ cut < stop ∧ cut + 1 = base + bytes (left ++ [b]) := by
  dsimp only
  rcases alternative_split g with one | ⟨left, b, right, j, k, rfl, tag, first, rest, size⟩
  · exact .inl ⟨one, by rw [enc.delimiter_eq, one.no_bar]; simp⟩
  · obtain ⟨active, one⟩ := bars b (by simp) tag
    obtain ⟨pc, inside, _, _⟩ := decoded_split enc (first.first_bar tag right)
    rw [ite_eq_left (And.intro active (by omega))]
    exact .inr ⟨left, b, right, j, k, rfl, tag, first, rest, size, pc, inside,
                by rw [pc]; simp [bytes_append, bytes, one, Nat.add_assoc]⟩

/-- Rules.Begin_Group starts at the instruction after Open. Closing and
Tail are exactly the boundaries on either side of the matched Close,
including any extra bytes for its multiplier. -/
theorem group_cut {o : Token} {h : Nat}
    (enc : Encoded decode base xs) (g : Grammar (o :: xs) h) (op : o.kind = .opening) :
    let stop := base + bytes xs
    let cut := delimiter decode stop .closing base 0
    ∃ body c tail j k, xs = body ++ c :: tail ∧ c.kind = .closing ∧
      Grammar body j ∧ Grammar tail k ∧ h = max (j + 1) k ∧
      cut = base + bytes body ∧ cut < stop ∧ decode cut = c ∧
      next cut stop (decode cut) = base + bytes (body ++ [c]) := by
  obtain ⟨body, c, tail, j, k, rfl, cl, inner, rest, size, cut⟩ := group_split g op
  exact ⟨body, c, tail, j, k, rfl, cl, inner, rest, size, decoded_split enc cut⟩

end Regpat.Segments
