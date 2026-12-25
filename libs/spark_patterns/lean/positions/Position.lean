import Init

/-! Position automata for parsed regular expressions. A leaf names its
occurrence in the expression. Different leaves may have identical labels. -/

namespace Glushkov

abbrev Label (α : Type) := Nat → α → Bool
abbrev Language (α : Type) := List α → Prop
abbrev Positions := Nat → Prop
abbrev Relation := Nat → Nat → Prop

variable {α : Type}

/-- Ordinary language concatenation. Either factor may be empty. -/
def product (X Y : Language α) : Language α :=
  fun w => ∃ x y, w = x ++ y ∧ X x ∧ Y y

/-- Any finite number of factors, including zero. -/
inductive Many (X : Language α) : Language α where
  | nil : Many X []
  | more {x y} : X x → Many X y → Many X (x ++ y)

inductive Expr where
  | zero  -- empty choice accumulator
  | eps
  | leaf (p : Nat)
  | alt (x y : Expr)
  | cat (x y : Expr)
  | star (x : Expr)
  | plus (x : Expr)
  | opt (x : Expr)

/-- The language specification does not mention positions beyond the
individual byte test. -/
def Expr.language (e : Expr) (label : Label α) : Language α :=
  match e with
  | .zero => fun _ => False
  | .eps => fun w => w = []
  | .leaf p => fun w => ∃ a, w = [a] ∧ label p a
  | .alt x y => fun w => x.language label w ∨ y.language label w
  | .cat x y => product (x.language label) (y.language label)
  | .star x => Many (x.language label)
  | .plus x => product (x.language label) (Many (x.language label))
  | .opt x => fun w => w = [] ∨ x.language label w

/-- The sets and relation are predicates. The final three fields record
their support invariant, proved when building each fragment. -/
structure Fragment where
  support : Positions
  nullable : Prop
  first : Positions
  last : Positions
  follow : Relation
  starts : ∀ {p}, first p → support p
  ends : ∀ {p}, last p → support p
  edge : ∀ {p q}, follow p q → support p ∧ support q

namespace Fragment

def eps : Fragment where
  support _ := False
  nullable := True
  first _ := False
  last _ := False
  follow _ _ := False
  starts := False.elim
  ends := False.elim
  edge := False.elim

def zero : Fragment := { eps with nullable := False }

def leaf (p : Nat) : Fragment where
  support i := i = p
  nullable := False
  first i := i = p
  last i := i = p
  follow _ _ := False
  starts := id
  ends := id
  edge := False.elim

def alt (X Y : Fragment) : Fragment where
  support i := X.support i ∨ Y.support i
  nullable := X.nullable ∨ Y.nullable
  first i := X.first i ∨ Y.first i
  last i := X.last i ∨ Y.last i
  follow i j := X.follow i j ∨ Y.follow i j
  starts := fun h => h.imp X.starts Y.starts
  ends := fun h => h.imp X.ends Y.ends
  edge := by
    rintro p q (h | h)
    · exact ⟨.inl (X.edge h).1, .inl (X.edge h).2⟩
    · exact ⟨.inr (Y.edge h).1, .inr (Y.edge h).2⟩

def cat (X Y : Fragment) : Fragment where
  support i := X.support i ∨ Y.support i
  nullable := X.nullable ∧ Y.nullable
  first i := X.first i ∨ (X.nullable ∧ Y.first i)
  last i := Y.last i ∨ (Y.nullable ∧ X.last i)
  follow i j := X.follow i j ∨ Y.follow i j ∨ (X.last i ∧ Y.first j)
  starts := fun h => h.imp X.starts (fun hy => Y.starts hy.2)
  ends := fun h => h.elim (fun hy => .inr (Y.ends hy)) (fun hx => .inl (X.ends hx.2))
  edge := by
    rintro p q (h | h | ⟨hx, hy⟩)
    · exact ⟨.inl (X.edge h).1, .inl (X.edge h).2⟩
    · exact ⟨.inr (Y.edge h).1, .inr (Y.edge h).2⟩
    · exact ⟨.inl (X.ends hx), .inr (Y.starts hy)⟩

/-- Star and plus add the same edges. Their empty-word tests differ. -/
def loop (X : Fragment) (empty : Prop) : Fragment where
  support := X.support
  nullable := empty
  first := X.first
  last := X.last
  follow i j := X.follow i j ∨ (X.last i ∧ X.first j)
  starts := X.starts
  ends := X.ends
  edge := fun h => h.elim X.edge (fun hx => ⟨X.ends hx.1, X.starts hx.2⟩)

def opt (X : Fragment) : Fragment := { X with nullable := True }

def Disjoint (X Y : Fragment) := ∀ ⦃p⦄, X.support p → Y.support p → False

end Fragment

def Expr.fragment : Expr → Fragment
  | .zero => .zero
  | .eps => .eps
  | .leaf p => .leaf p
  | .alt x y => .alt x.fragment y.fragment
  | .cat x y => .cat x.fragment y.fragment
  | .star x => .loop x.fragment True
  | .plus x => .loop x.fragment x.fragment.nullable
  | .opt x => .opt x.fragment

/-- Each position occurs at most once. Position zero is reserved for the
initial state of the streaming algorithm. -/
def Expr.WellFormed : Expr → Prop
  | .zero | .eps => True
  | .leaf p => p ≠ 0
  | .alt x y | .cat x y =>
      x.WellFormed ∧ y.WellFormed ∧ x.fragment.Disjoint y.fragment
  | .star x | .plus x | .opt x => x.WellFormed

theorem Expr.fresh {e : Expr} (hw : e.WellFormed) : ¬e.fragment.support 0 := by
  induction e with
  | zero | eps => exact id
  | leaf p => exact fun h => hw (Eq.symm h)
  | alt x y ix iy | cat x y ix iy =>
    exact fun h => Or.elim h (ix hw.1) (iy hw.2.1)
  | star x ih | plus x ih | opt x ih => exact ih hw

/-- A nonempty path. Each visited position consumes exactly one letter. -/
inductive Path (edge : Relation) (label : Label α) : Nat → List α → Nat → Prop where
  | single {p a} : label p a → Path edge label p [a] p
  | cons {p q r a w} :
      label p a → edge p q → Path edge label q w r → Path edge label p (a :: w) r

def Fragment.Run (F : Fragment) (label : Label α) : Language α :=
  fun w => ∃ p q, F.first p ∧ Path F.follow label p w q ∧ F.last q

def Fragment.Accepts (F : Fragment) (label : Label α) : Language α :=
  fun w => (w = [] ∧ F.nullable) ∨ F.Run label w

end Glushkov
