import Language
import Offsets

/-! A total interpreter on half-open bytecode intervals. It computes
one result rather than generating the ordered list of all successes.
Its continuation is the rest of the match, including any enclosing
captures. The stack equations below explain how to represent it. -/

namespace Regpat.Machine
open Segments Source

variable {C : Type}

abbrev Cont (C : Type) := Cursor C → Option (Cursor C)
abbrev Action (C : Type) := Cont C → Cont C

structure Tape where
  decode : Nat → Token
  bars : Bool

def Stored (d : Tape) (pc : Nat) (xs : Code) : Prop :=
  Encoded d.decode pc xs ∧ ∀ b ∈ xs, b.kind = .bar → d.bars = true ∧ b.cost = 1

def cut (d : Tape) (pc stop : Nat) : Nat :=
  if d.bars ∧ pc < stop then delimiter d.decode stop .alternative pc 0
  else stop

theorem delimiter_bounds (d : Tape) (pc stop depth : Nat) (mode : Target) :
    min pc stop ≤ delimiter d.decode stop mode pc depth ∧
    delimiter d.decode stop mode pc depth ≤ stop := by
  rw [delimiter]
  split
  · dsimp only
    split
    · omega
    · have := delimiter_bounds d (next pc stop (d.decode pc)) stop
        (nesting (d.decode pc).kind depth) mode
      unfold next at *
      omega
  · omega
termination_by stop - pc
decreasing_by
  have := (d.decode pc).positive
  unfold next
  omega

theorem cut_bounds (d : Tape) (pc stop : Nat) :
    min pc stop ≤ cut d pc stop ∧ cut d pc stop ≤ stop := by
  unfold cut
  split
  · exact delimiter_bounds d pc stop 0 .alternative
  · omega

/-- Collapse an entire run of a repeated atom into a progression. The
count refers to the initial position, before performing mandatory copies.
For zero width it is irrelevant. -/
def offsets (a : Labels C) (pc : Nat) (s : Cursor C) : List Nat :=
  let width := a.width pc s.captures
  let test := primitive (a.width pc) (a.accepts pc)
  let n := if width = 0 then 0 else count test (a.limit pc s) s
  choices (a.priority pc) s.pos (a.low pc) n width (a.accepts pc s)

def decideCopy (p : Preference) (lo : Nat) (leave take : Option C) : Option C :=
  if 0 < lo then take else
    match p with
    | .lazy => leave.orElse fun _ => take
    | .greedy => take.orElse fun _ => leave

/-- The input offset and registers on entry are retained separately
for the two children. Failing after an inner match can retry the body. -/
def iterate (a : Labels C) (pc closeAt room : Nat) (body : Action C)
    (tail : Cont C) : Nat → Nat → Cont C
  | 0, lo, s => if lo = 0 then tail s else none
  | hi+1, lo, s =>
    if hi+1 < lo ∨ room = 0 then none else
      let resume := fun t =>
        let u := a.close pc s.pos t
        if t.pos = s.pos ∧ lo - 1 = 0 then tail u
        else iterate a pc closeAt room body tail
          (min hi (a.last - t.pos + (lo - 1) + 1)) (lo - 1) u
      decideCopy (a.priority closeAt) lo (tail s) (body resume s)
termination_by hi _ _ => hi
decreasing_by omega

/-- This definition is well founded even for malformed bytecode. It
tests frame room at entry and refuses a missing closing delimiter. -/
def eval (a : Labels C) (d : Tape) (room : Nat) (mode : Form) (pc stop : Nat)
    (k : Cont C) (s : Cursor C) : Option (Cursor C) :=
  match mode with
  | .expression =>
    let atBar := cut d pc stop
    let left := eval a d room .chain pc atBar k s
    if atBar = stop then left else
      left.orElse fun _ => eval a d room .expression (atBar + 1) stop k s
  | .chain =>
    if pc ≥ stop then k s else
      let t := d.decode pc
      let rest := next pc stop t
      match t.kind with
      | .other =>
        (offsets a pc s).findSome? fun pos =>
          eval a d room .chain rest stop k ⟨pos, s.captures⟩
      | .opening =>
        let closeAt := delimiter d.decode stop .closing rest 0
        if closeAt < rest ∨ stop ≤ closeAt then none else
          let after := next closeAt stop (d.decode closeAt)
          let inside := fun r u => eval a d (room - 1) .expression rest closeAt r u
          let tail := fun u => eval a d room .chain after stop k u
          iterate a pc closeAt room inside tail (a.budget closeAt s) (a.low closeAt) s
      | .bar | .closing => none
termination_by 2 * (stop - pc) + (match mode with | .expression => 1 | .chain => 0)
decreasing_by
  all_goals
    have pos := (d.decode pc).positive
    have bound := cut_bounds d pc stop
    first | omega | simp +zetaDelta only [next] at *; omega

end Regpat.Machine
