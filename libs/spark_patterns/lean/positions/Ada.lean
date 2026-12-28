/-! Representation boundary for the exported equations. Restrict Symbols to
one-based arrays and frontiers to zero-based rows. Keep the String origin.
The target has 32-bit Standard.Integer. -/
namespace Ada

scoped notation "maxInt" => (2147483647 : Nat)
abbrev Byte := Fin 256
abbrev Mask := Fin 64 → Bool
abbrev Frontier (last : Nat) := Fin (last + 1) → Mask

inductive Kind where
  | Letter | Open | Bar | Close
  deriving DecidableEq

inductive Multiplier where
  | Once | Maybe | Star | Plus
  deriving DecidableEq

structure Symbol where
  Op : Kind
  Repeat : Multiplier
  Bytes : Byte → Bool

structure Symbols where
  data : List Symbol
  bounded : data.length ≤ maxInt

structure Text where
  data : List Byte
  first : Nat
  positive : 1 ≤ first
  bounded : first + data.length ≤ maxInt + 1
  origin : first ≤ maxInt

-- Null strings can have unusual bounds. Their origin is unobservable in
-- this fragment. Every use of Text'First must prove the string nonempty.
abbrev Text.originAt (s : Text) (_ : 0 < s.data.length) := s.first

structure Effect where
  Nullable : Bool
  First : Mask
  Marked_Last : Bool
  Targets : Mask

structure Fragment (lo hi : Nat) where
  Value : Effect
  Through : Nat
  bounds : lo ≤ Through ∧ Through ≤ hi

def Fragment.widen {lo mid hi : Nat} (r : Fragment mid hi) (h : lo ≤ mid) :
    Fragment lo hi := ⟨r.Value, r.Through, Nat.le_trans h r.bounds.1, r.bounds.2⟩

abbrev add (x y : Nat) (_ : x + y ≤ maxInt) := x + y
abbrev sub (x y : Nat) (_ : y ≤ x) := x - y
abbrev mul (x y : Nat) (_ : x * y ≤ maxInt) := x * y
abbrev positive (i : Nat) (_ : 1 ≤ i ∧ i ≤ maxInt) := i

def maskOr (x y : Mask) : Mask := fun j => x j || y j
def maskAnd (x y : Mask) : Mask := fun j => x j && y j

abbrev Symbols.get (s : Symbols) (i : Nat) (h : 1 ≤ i ∧ i ≤ s.data.length) :=
  s.data[i-1]'(by omega)

abbrev Text.get (s : Text) (i : Nat) (h : s.first ≤ i ∧ i < s.first + s.data.length) :=
  s.data[i-s.first]'(by omega)

abbrev Width : Nat := 64

macro "ada_bounds" : tactic =>
  `(tactic| first | assumption |
    ((try simp +zetaDelta only [add, mul, sub, positive, Width, Text.originAt] at *) <;> omega))

end Ada
