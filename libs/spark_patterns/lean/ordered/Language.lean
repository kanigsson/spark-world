import Atoms
import Groups
import Segments

/-! An interpretation of the token grammar. The only use of an address
in this semantics is as a label for an occurrence in the source. An atom
tries its individual copies and a group tries each body success with its
own closing capture. There are no jumps, mutable frames or search filters. -/

namespace Regpat.Source
open Segments

variable {C : Type}

abbrev Language (C : Type) := Cursor C → Tree (Cursor C)

/-- Fix the input and flags. Registers can be any type. The choice of
atom and the slot written at a closing parenthesis are source labels. -/
structure Labels (C : Type) where
  first : Nat
  last : Nat
  priority : Nat → Preference
  low : Nat → Nat
  high : Nat → Option Nat
  interval : ∀ pc n, high pc = some n → low pc ≤ n
  width : Nat → C → Nat
  accepts : Nat → Cursor C → Bool
  fits : ∀ pc s, s.pos ≤ last → accepts pc s → s.pos + width pc s.captures ≤ last
  save : Nat → Nat → Cursor C → C

namespace Labels

def limit (a : Labels C) (pc : Nat) (s : Cursor C) : Nat :=
  (a.high pc).getD (if a.width pc s.captures = 0 then a.low pc else a.last - s.pos)

def budget (a : Labels C) (pc : Nat) (s : Cursor C) : Nat :=
  (a.high pc).getD (a.last - s.pos + a.low pc + 1)

def atom (a : Labels C) (pc : Nat) (s : Cursor C) : Tree (Cursor C) :=
  let lo := a.low pc
  let hi := a.limit pc s
  if lo ≤ hi then
    copies (a.priority pc) (primitive (a.width pc) (a.accepts pc)) lo (hi - lo) s
  else .fail

def close (a : Labels C) (pc pos : Nat) (t : Cursor C) : Cursor C :=
  ⟨t.pos, a.save pc pos t⟩

def captured (a : Labels C) (pc : Nat) (body : Language C) : Language C :=
  fun s => (body s).bind fun t => .hit (a.close pc s.pos t)

def group (a : Labels C) (pc stop : Nat) (body tail : Language C) : Language C :=
  fun s => repeatGroup (a.priority stop) (a.captured pc body) tail (a.budget stop s)
    (a.low stop) s

end Labels

inductive Form where
  | expression
  | chain

/-- The language as a function returning all ordered successes. For
alternation both branches see the original cursor. For concatenation
each success starts a fresh evaluation of the tail. -/
inductive Reads (a : Labels C) : Form → Nat → Code → Nat → Language C → Prop where
  | single {pc xs h f} :
      Reads a .chain pc xs h f → Reads a .expression pc xs h f
  | split {pc xs ys h k f g} {b : Token} :
      b.kind = .bar → Reads a .chain pc xs h f →
      Reads a .expression (pc + bytes xs + b.cost) ys k g →
      Reads a .expression pc (xs ++ b :: ys) (max h k) (fun s => .choice (f s) (g s))
  | empty {pc} : Reads a .chain pc [] 0 Tree.hit
  | atom {pc xs h f} {t : Token} :
      t.kind = .other → Reads a .chain (pc + t.cost) xs h f →
      Reads a .chain pc (t :: xs) h (fun s => (a.atom pc s).bind f)
  | group {pc xs ys h k body tail} {o c : Token} :
      o.kind = .opening → c.kind = .closing →
      Reads a .expression (pc + o.cost) xs h body →
      Reads a .chain (pc + o.cost + bytes xs + c.cost) ys k tail →
      Reads a .chain pc (o :: (xs ++ c :: ys)) (max (h + 1) k)
        (a.group pc (pc + o.cost + bytes xs) body tail)

def Shape : Form → Code → Nat → Prop
  | .expression => Grammar
  | .chain => Branch

theorem Reads.shape {a : Labels C} {p pc xs h f} (r : Reads a p pc xs h f) :
    Shape p xs h := by
  induction r with
  | single _ ih => exact Branch.grammar ih
  | split bar _ _ left right =>
    exact (Branch.grammar left).append (.plain (.inr bar) right)
  | empty => exact Branch.nil
  | atom tag _ ih => exact Branch.plain tag ih
  | group op cl _ _ body tail => exact Branch.group op cl body tail

private def weight (p : Form) (xs : Code) :=
  2 * xs.length + (match p with | .expression => 1 | .chain => 0)

/-- Every legal structural scan has a source interpretation. This includes
empty expressions and empty alternatives on either side of a bar. -/
theorem read (a : Labels C) (pc : Nat) (p : Form) (xs : Code) (h : Nat) (ok : Shape p xs h) :
    ∃ f, Reads a p pc xs h f := by
  induction n : weight p xs using Nat.strongRecOn generalizing pc p xs h with
  | ind n ih =>
  subst n
  cases p with
  | expression =>
    rcases alternative_split ok with one | ⟨left, b, right, j, k, rfl, bar, l, r, rfl⟩
    · obtain ⟨f, df⟩ := ih _ (by simp [weight]) pc .chain xs h one rfl
      exact ⟨_, .single df⟩
    · obtain ⟨f, df⟩ := ih _ (by simp [weight]; omega) pc .chain left j l rfl
      obtain ⟨g, dg⟩ := ih _ (by simp [weight]; omega) (pc + bytes left + b.cost) .expression right k r rfl
      exact ⟨_, .split bar df dg⟩
  | chain =>
    change Branch xs h at ok
    cases ok with
    | nil => exact ⟨_, .empty⟩
    | @plain t ys k tag tail =>
      obtain ⟨f, df⟩ := ih _ (by simp [weight]) (pc + t.cost) .chain ys h tail rfl
      exact ⟨_, .atom tag df⟩
    | @group o c body tail j k op cl inside rest =>
      obtain ⟨f, df⟩ := ih _ (by simp [weight]; omega) (pc + o.cost) .expression body j inside rfl
      obtain ⟨g, dg⟩ := ih _ (by simp [weight]; omega) (pc + o.cost + bytes body + c.cost) .chain tail k rest rfl
      exact ⟨_, .group op cl df dg⟩

/-- The high bound is an input boundary, so empty successes are admitted. -/
def Bounded (last : Nat) (f : Language C) : Prop :=
  ∀ s, s.pos ≤ last → ∀ t ∈ (f s).results, s.pos ≤ t.pos ∧ t.pos ≤ last

private theorem bind_bounded {last : Nat} {s : Cursor C} {t : Tree (Cursor C)}
    {f : Language C} (first : ∀ u ∈ t.results, s.pos ≤ u.pos ∧ u.pos ≤ last)
    (tail : Bounded last f) : ∀ v ∈ (t.bind f).results, s.pos ≤ v.pos ∧ v.pos ≤ last := by
  intro v member
  rw [Tree.bind_results, List.mem_flatMap] at member
  obtain ⟨u, hu, hv⟩ := member
  obtain ⟨mono, fits⟩ := first u hu
  obtain ⟨mono', fits'⟩ := tail u fits v hv
  exact ⟨Nat.le_trans mono mono', fits'⟩

private theorem optional_mem {p : Preference} {x y : Tree C} {u : C}
    (h : u ∈ (optionalChoice p x y).results) : u ∈ x.results ∨ u ∈ y.results := by
  cases p <;> simp_all [optionalChoice, Tree.results, or_comm]

private theorem optional_bounded (a : Labels C) (pc extra : Nat) :
    Bounded a.last (optional (a.priority pc) (primitive (a.width pc) (a.accepts pc)) extra) := by
  induction extra with
  | zero => simp [Bounded, optional, Tree.results]
  | succ extra ih =>
    intro s inside t member
    rw [optional] at member
    rcases optional_mem member with stop | more
    · simp [Tree.results] at stop
      subst t
      exact ⟨Nat.le_refl _, inside⟩
    cases test : a.accepts pc s with
    | false => simp [primitive, test, Tree.results] at more
    | true =>
      have limit := a.fits pc s inside test
      cases width : a.width pc s.captures with
      | zero => simp [primitive, test, width, Tree.results] at more; subst t; omega
      | succ d =>
        simp only [primitive, test, ite_true, width, Tree.results] at more
        obtain ⟨left, right⟩ := ih (s.move (d+1)) (by simp [Cursor.move]; omega) t more
        simp only [Cursor.move] at left
        omega

private theorem copies_bounded (a : Labels C) (pc lo extra : Nat) :
    Bounded a.last (copies (a.priority pc) (primitive (a.width pc) (a.accepts pc)) lo extra) := by
  induction lo generalizing extra with
  | zero => simpa only [copies] using optional_bounded a pc extra
  | succ lo ih =>
    intro s inside t member
    rw [copies] at member
    cases test : a.accepts pc s with
    | false => simp [primitive, test, Tree.results] at member
    | true =>
      have limit := a.fits pc s inside test
      cases width : a.width pc s.captures with
      | zero =>
        apply ih 0 s inside
        simpa [primitive, test, width, Tree.results] using member
      | succ d =>
        simp only [primitive, test, ite_true, width, Tree.results] at member
        obtain ⟨left, right⟩ := ih extra (s.move (d+1)) (by simp [Cursor.move]; omega) t member
        simp only [Cursor.move] at left
        omega

theorem Labels.atom_bounded (a : Labels C) (pc : Nat) : Bounded a.last (a.atom pc) := by
  intro s inside t member
  unfold atom at member
  dsimp only at member
  split at member
  · exact copies_bounded a pc _ _ s inside t member
  · simp [Tree.results] at member

theorem Labels.captured_bounded {a : Labels C} {body : Language C} (pc : Nat)
    (bounds : Bounded a.last body) : Bounded a.last (a.captured pc body) := by
  intro s inside
  apply bind_bounded (bounds s inside)
  intro t fit u member
  simp [Tree.results] at member
  subst u
  exact ⟨Nat.le_refl _, fit⟩

private theorem repeated_bounded {last : Nat} {body tail : Language C} (p : Preference)
    (inside : Bounded last body) (after : Bounded last tail) (hi lo : Nat) :
    Bounded last (repeatGroup p body tail hi lo) := by
  induction hi generalizing lo with
  | zero =>
    intro s fit t member
    rw [repeatGroup] at member
    split at member
    · exact after s fit t member
    · simp [Tree.results] at member
  | succ hi ih =>
    intro s fit t member
    have resume : Bounded last (fun u =>
      if u.pos = s.pos ∧ lo - 1 = 0 then tail u else repeatGroup p body tail hi (lo - 1) u) := by
      intro u inside'
      dsimp only
      split
      · exact after u inside'
      · exact ih _ u inside'
    have more := bind_bounded (inside s fit) resume
    rw [repeatGroup] at member
    split at member
    · simp [Tree.results] at member
    · dsimp only at member
      split at member
      · exact more t member
      · rcases optional_mem member with done | rest
        · exact after s fit t done
        · exact more t rest

theorem Reads.bounded {a : Labels C} {p pc xs h f} (r : Reads a p pc xs h f) :
    Bounded a.last f := by
  induction r with
  | single _ ih => exact ih
  | split _ _ _ left right =>
    intro s fit t member
    rcases List.mem_append.mp member with x | y
    · exact left s fit t x
    · exact right s fit t y
  | empty =>
    intro s fit t member
    simp [Tree.results] at member
    subst t
    exact ⟨Nat.le_refl _, fit⟩
  | atom _ _ ih =>
    intro s fit
    exact bind_bounded (a.atom_bounded _ s fit) ih
  | group _ _ _ _ body tail =>
    intro s fit
    exact repeated_bounded _ (Labels.captured_bounded _ body) tail _ _ s fit

end Regpat.Source
