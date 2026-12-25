import Position

/-! Summarize the image of an arbitrary active set without constructing
a follow matrix. The bit operations are executable, independent of the
physical set representation. -/

namespace Glushkov

abbrev Bits := Nat → Bool

structure Effect where
  nullable : Bool
  first : Bits
  markedLast : Bool
  targets : Bits

/-- A conditional set union, at a single bit. -/
def unionIf (enabled x y : Bool) := if enabled then x || y else x

theorem unionIf_eq (enabled x y : Bool) : unionIf enabled x y = (x || (enabled && y)) := by
  cases enabled <;> simp [unionIf]

namespace Effect

def eps : Effect where
  nullable := true
  first _ := false
  markedLast := false
  targets _ := false

def zero : Effect := { eps with nullable := false }

def leaf (A : Bits) (p : Nat) : Effect where
  nullable := false
  first i := i == p
  markedLast := A p
  targets _ := false

def alt (X Y : Effect) : Effect where
  nullable := X.nullable || Y.nullable
  first i := X.first i || Y.first i
  markedLast := X.markedLast || Y.markedLast
  targets j := X.targets j || Y.targets j

def cat (X Y : Effect) : Effect where
  nullable := X.nullable && Y.nullable
  first i := unionIf X.nullable (X.first i) (Y.first i)
  markedLast := Y.markedLast || (Y.nullable && X.markedLast)
  targets j := X.targets j || Y.targets j || (X.markedLast && Y.first j)

def loop (X : Effect) (empty : Bool) : Effect :=
  { X with
    nullable := empty
    targets := fun j => unionIf X.markedLast (X.targets j) (X.first j) }

def opt (X : Effect) : Effect := { X with nullable := true }

end Effect

def Expr.effect (e : Expr) (A : Bits) : Effect :=
  match e with
  | .zero => .zero
  | .eps => .eps
  | .leaf p => .leaf A p
  | .alt x y => .alt (x.effect A) (y.effect A)
  | .cat x y => .cat (x.effect A) (y.effect A)
  | .star x => .loop (x.effect A) true
  | .plus x => let r := x.effect A; .loop r r.nullable
  | .opt x => .opt (x.effect A)

/-- An active position belongs to P. -/
def hit (A : Bits) (P : Positions) := ∃ i, A i ∧ P i

/-- The four projection equations, pointwise for the two sets. -/
structure Projects (r : Effect) (F : Fragment) (A : Bits) : Prop where
  nullable : r.nullable ↔ F.nullable
  first : ∀ i, r.first i ↔ F.first i
  markedLast : r.markedLast ↔ hit A F.last
  targets : ∀ j, r.targets j ↔ hit A (fun i => F.follow i j)

namespace Projects

variable {A : Bits} {P Q : Positions} {c : Prop}
  {X Y : Fragment} {r s : Effect}

private theorem union :
    hit A (fun i => P i ∨ Q i) ↔ hit A P ∨ hit A Q := by
  constructor
  · rintro ⟨i, ha, h | h⟩
    · exact .inl ⟨i, ha, h⟩
    · exact .inr ⟨i, ha, h⟩
  · rintro (⟨i, ha, h⟩ | ⟨i, ha, h⟩)
    · exact ⟨i, ha, .inl h⟩
    · exact ⟨i, ha, .inr h⟩

private theorem gate :
    hit A (fun i => c ∧ P i) ↔ c ∧ hit A P := by
  constructor
  · rintro ⟨i, ha, hc, hp⟩
    exact ⟨hc, i, ha, hp⟩
  · rintro ⟨hc, i, ha, hp⟩
    exact ⟨i, ha, hc, hp⟩

private theorem cross :
    hit A (fun i => P i ∧ c) ↔ hit A P ∧ c := by
  constructor
  · rintro ⟨i, ha, hp, hc⟩
    exact ⟨⟨i, ha, hp⟩, hc⟩
  · rintro ⟨⟨i, ha, hp⟩, hc⟩
    exact ⟨i, ha, hp, hc⟩

theorem zero : Projects .zero .zero A := by
  constructor <;> simp [Effect.zero, Effect.eps, Fragment.zero, Fragment.eps, hit]

theorem eps : Projects .eps .eps A := by
  constructor <;> simp [Effect.eps, Fragment.eps, hit]

theorem leaf (p : Nat) : Projects (.leaf A p) (.leaf p) A := by
  constructor <;> simp [Effect.leaf, Fragment.leaf, hit]

theorem alt (x : Projects r X A) (y : Projects s Y A) :
    Projects (r.alt s) (X.alt Y) A := by
  constructor <;> simp [Effect.alt, Fragment.alt, x.nullable, y.nullable,
    x.first, y.first, x.markedLast, y.markedLast, x.targets, y.targets, union]

theorem cat (x : Projects r X A) (y : Projects s Y A) :
    Projects (r.cat s) (X.cat Y) A := by
  constructor <;> simp [Effect.cat, Fragment.cat, x.nullable, y.nullable,
    x.first, y.first, x.markedLast, y.markedLast, x.targets, y.targets,
    unionIf_eq, union, gate, cross, or_assoc]

theorem loop (x : Projects r X A) {b : Bool} {empty : Prop} (h : b ↔ empty) :
    Projects (r.loop b) (X.loop empty) A := by
  constructor
  · exact h
  · exact x.first
  · exact x.markedLast
  · simp [Effect.loop, Fragment.loop, unionIf_eq, x.first, x.markedLast, x.targets, union, cross]

theorem opt (x : Projects r X A) : Projects r.opt X.opt A :=
  ⟨by simp [Effect.opt, Fragment.opt], x.first, x.markedLast, x.targets⟩

end Projects

/-- No assumption about reachability or disjointness is needed to compute
the four projections of an expression's fragment. -/
theorem Expr.projects (e : Expr) (A : Bits) :
    Projects (e.effect A) e.fragment A := by
  induction e with
  | zero => exact .zero
  | eps => exact .eps
  | leaf p => exact .leaf p
  | alt _ _ x y => exact x.alt y
  | cat _ _ x y => exact x.cat y
  | star _ x => exact x.loop (by simp)
  | plus _ x => exact x.loop x.nullable
  | opt _ x => exact x.opt

end Glushkov
