/-! Runtime for the nonnegative fragment of SPARK with 32-bit Integer. -/
namespace Ada

scoped notation "maxInt" => (2147483647 : Nat)
abbrev Byte := Fin 256

-- Preserve both bounds, even for null arrays. Only non-null bounds must
-- lie in the index subtype. Array values have no padding or default element.
structure Arr (lo hi : Nat) (α : Type) where
  first : Int
  last : Int
  data : List α
  bounds : data.length = (last + 1 - first).toNat ∧
    (first ≤ last → ↑lo ≤ first ∧ last ≤ ↑hi) ∧
    -2147483648 ≤ first ∧ first ≤ 2147483647 ∧
    -2147483648 ≤ last ∧ last ≤ 2147483647

abbrev Text := Arr 1 maxInt Byte

namespace Arr
variable {lo hi : Nat} {α : Type}

theorem info (a : Arr lo hi α) :
    a.data.length ≤ hi + 1 - lo ∧
    (a.first > a.last ∧ a.data.length = 0 ∨
     ↑lo ≤ a.first ∧ a.last ≤ ↑hi ∧ ↑a.data.length = a.last + 1 - a.first) := by
  have := a.bounds
  omega

abbrev get (a : Arr lo hi α) (i : Nat) (h : a.first ≤ ↑i ∧ ↑i ≤ a.last) : α :=
  a.data[i - a.first.toNat]'(by have := a.bounds; omega)

def build (l u : Nat) (h : lo ≤ l ∧ l ≤ u ∧ u ≤ hi ∧ hi ≤ maxInt)
    (f : ∀ i : Nat, l ≤ i ∧ i ≤ u → α) : Arr lo hi α :=
  ⟨l, u, List.ofFn fun j : Fin (u+1-l) => f (l+j.val) (by omega),
    by rw [List.length_ofFn]; omega⟩

theorem first_build {l u : Nat} {h} {f} :
    (build (lo := lo) (hi := hi) (α := α) l u h f).first = ↑l := rfl

theorem last_build {l u : Nat} {h} {f} :
    (build (lo := lo) (hi := hi) (α := α) l u h f).last = ↑u := rfl

theorem get_build {l u : Nat} {h} {f} {i : Nat} {p} :
    (build (lo := lo) (hi := hi) (α := α) l u h f).get i p =
    f i (by change (l : Int) ≤ ↑i ∧ (i : Int) ≤ ↑u at p; omega) := by
  change (l : Int) ≤ ↑i ∧ (i : Int) ≤ ↑u at p
  simp only [get, build, List.getElem_ofFn, Int.toNat_natCast]
  congr 1
  omega

end Arr

abbrev add (x y : Nat) (_ : x + y ≤ maxInt) := x + y
abbrev sub (x y : Nat) (_ : y ≤ x) := x - y
abbrev mul (x y : Nat) (_ : x * y ≤ maxInt) := x * y
abbrev natBound (i : Int) (_ : 0 ≤ i) := i.toNat
abbrev checked (lo hi i : Nat) (_ : lo ≤ i ∧ i ≤ hi) := i

def arrayOr {n : Nat} (x y : Fin n → Bool) := fun j => x j || y j
def arrayAnd {n : Nat} (x y : Fin n → Bool) := fun j => x j && y j

macro "ada_bounds" "[" extra:Lean.Parser.Tactic.simpLemma,* "]" : tactic =>
  `(tactic| first | assumption |
    ((try simp only [Bool.and_eq_true, decide_eq_true_eq, $extra,*] at *) <;>
     (try simp +zetaDelta only [add, mul, sub, checked, natBound,
      Arr.first_build, Arr.last_build, Int.natCast_zero, and_true, true_and] at *) <;> omega))

end Ada
