import Correspondence

namespace Correspondence.History

-- One exact comparison, oriented from the newer file to its parent.
structure Layer where
  m : Nat
  n : Nat
  eq : EqualAt
  p : Grid
  s : Grid
  hp : Prefix eq p
  hs : Suffix eq s m n

def Layer.flag (t : Layer) (i j : Nat) (k : Bool) : Prop :=
  (0 < i ∧ i ≤ t.m) ∧ Eligible t.eq t.n i j k ∧
    t.p t.m t.n = Through t.p t.s i j k

def Layer.witness (t : Layer) (i j : Nat) (k : Bool) : Prop :=
  (0 < i ∧ i ≤ t.m) ∧ Via t.eq t.m t.n i j k (t.p t.m t.n)

theorem Layer.exact (t : Layer) (i j : Nat) (k : Bool) :
    t.flag i j k ↔ t.witness i j k := by
  unfold flag witness
  exact and_congr_right fun h => global_crossing t.hp t.hs h.1 h.2 j k

-- These are the two existential postconditions of Steps.Advance.
abbrev Positions := Nat → Prop

def parents (t : Layer) (a : Positions) : Positions :=
  fun j => ∃ i, a i ∧ t.flag i j true

def introduced (t : Layer) (a : Positions) : Prop :=
  ∃ i, a i ∧ ∃ j, t.flag i j false

inductive Answer
  | origin (depth : Nat)
  | pending (line : Nat)

-- A finite prefix can contain both origins and unresolved positions.
def reported : List Layer → Positions → Answer → Prop
  | [], a, .pending j => a j
  | [], _, .origin _ => False
  | t :: _, a, .origin 0 => introduced t a
  | t :: ts, a, .origin (d+1) => reported ts (parents t a) (.origin d)
  | t :: ts, a, .pending j => reported ts (parents t a) (.pending j)

-- Follow a single possible lineage. Each edge has a complete shortest
-- script as witness. No requirement to realize two alternatives at once.
def lineage : List Layer → Nat → Answer → Prop
  | [], i, .pending j => i = j
  | [], _, .origin _ => False
  | t :: _, i, .origin 0 => ∃ j, t.witness i j false
  | t :: ts, i, .origin (d+1) =>
      ∃ j, t.witness i j true ∧ lineage ts j (.origin d)
  | t :: ts, i, .pending k =>
      ∃ j, t.witness i j true ∧ lineage ts j (.pending k)

theorem compose (ts : List Layer) (a : Positions) (answer : Answer) :
    reported ts a answer ↔ ∃ i, a i ∧ lineage ts i answer := by
  induction ts generalizing a answer with
  | nil => cases answer <;> simp [reported, lineage]
  | cons t ts ih =>
    have step (r : Answer) : reported ts (parents t a) r ↔
        ∃ i, a i ∧ ∃ j, t.witness i j true ∧ lineage ts j r := by
      rw [ih]
      constructor
      · rintro ⟨j,⟨i,hi,h⟩,w⟩
        exact ⟨i,hi,j,(t.exact i j true).mp h,w⟩
      · rintro ⟨i,hi,j,h,w⟩
        exact ⟨j,⟨i,hi,(t.exact i j true).mpr h⟩,w⟩
    cases answer with
    | pending j => simpa only [reported, lineage] using step (.pending j)
    | origin d =>
      cases d with
      | zero => simp only [reported, introduced, lineage, Layer.exact]
      | succ d => simpa only [reported, lineage] using step (.origin d)

theorem single (ts : List Layer) (i : Nat) (answer : Answer) :
    reported ts (fun x => x = i) answer ↔ lineage ts i answer := by
  simp [compose]

#print axioms single
end Correspondence.History
