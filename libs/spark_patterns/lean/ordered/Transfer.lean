import Frames

/-! Only a one-step correspondence is needed for a different state
representation. This theorem does not require a bijection. For instance,
the unused part of the SPARK frame array need not occur in the model. -/

namespace Regpat.Machine
open Segments Source

variable {C X : Type}

def projectStep (view : X → State C) : Node X (Cursor C) → Step C
  | .reject => .reject
  | .accept r => .accept r
  | .jump x => .jump (view x)
  | .fork x y => .fork (view x) (view y)

/-- The four constructor equations determine the answer of any
well-founded realization of the stack machine. -/
theorem transfer (a : Labels C) (d : Tape) (peak : Nat)
    (move : X → Node X (Cursor C)) (wf : WellFounded (Earlier move))
    (solve : X → Option (Cursor C)) (view : X → State C)
    (rule : ∀ x, projectStep view (move x) = expand a d peak (view x))
    (execute : ∀ x, solve x = (move x).select solve) (x : X) :
    solve x = value a d peak (view x) := by
  induction x using wf.induction with
  | h x ih =>
    rw [execute, frame_equation, ← rule]
    change ∀ y, (move x).child y → _ at ih
    cases eq : move x with
    | reject | accept => rfl
    | jump u =>
      rw [eq] at ih
      exact ih u rfl
    | fork u v =>
      rw [eq] at ih
      simp only [projectStep, Node.select, ih u (.inl rfl), ih v (.inr rfl)]

/-- Combine a lexical scan, the encoding of its tokens, a local state
mapping, the solver equations and the outer search. The entry state
is required only at admissible indices, so an empty window is legal.
The result lists every successful start and path in priority order and
takes the first, or the distinguished missing value. -/
theorem verified_search {M : Type} {d : Tape} {xs : Code} {h : Nat}
    (a : Labels C) (enc : Stored d 0 xs) (ok : Segments.scan xs 0 0 = some (0, h))
    (move : X → Node X (Cursor C)) (wf : WellFounded (Earlier move))
    (solve : X → Option (Cursor C)) (view : X → State C)
    (rule : ∀ x, projectStep view (move x) = expand a d h (view x))
    (execute : ∀ x, solve x = (move x).select solve)
    (initial : C) (project : Nat → Cursor C → M) (missing : M) (maxStart : Nat)
    (trial : Nat → Option (Cursor C)) (answer : Nat → M)
    (entry : ∀ i, a.first ≤ i → i ≤ min a.last maxStart →
      ∃ x, view x = ⟨.segment .expression 0 (bytes xs), [], ⟨i, initial⟩⟩ ∧ trial i = solve x)
    (outer : ∀ i, a.first ≤ i → answer i =
      if i > min a.last maxStart then missing else
        match trial i with
        | none => answer (i + 1)
        | some r => project i r) :
    ∃ f, Reads a .expression 0 xs h f ∧ Bounded a.last f ∧
      answer a.first = (projected (fun i => f ⟨i, initial⟩) project a.first
        (min a.last maxStart)).head?.getD missing := by
  obtain ⟨f, reading⟩ := read a 0 .expression xs h (scan_grammar.mp ok)
  refine ⟨f, reading, reading.bounded, try_from_first _ trial project missing answer _ _ ?_ ?_⟩
  case refine_2 =>
    intro i low
    rw [outer i low]
    cases trial i <;> rfl
  intro i low high
  obtain ⟨x, start, result⟩ := entry i low high
  rw [result, transfer a d h move wf solve view rule execute, start]
  simpa only [value, List.length_nil, Nat.sub_zero, pending, Nat.zero_add] using
    trial_correct a reading enc ⟨i, initial⟩ (by dsimp; omega)

end Regpat.Machine
