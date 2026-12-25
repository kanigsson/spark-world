import Correct

/-! An explicit stack machine. The frozen frames are the continuations
of Machine.eval in first-order form. The state has no source tree.
A probe stores the untried offsets in the order of tryEndpoints. -/

namespace Regpat.Machine
open Segments Source

variable {C : Type}

structure Region where
  pc : Nat
  inside : Nat
  closeAt : Nat
  tail : Nat
  stop : Nat

structure Frame where
  region : Region
  high : Nat
  low : Nat
  entered : Nat

inductive Point where
  | segment (mode : Form) (pc stop : Nat)
  | group (region : Region) (high low : Nat)
  | probe (pc stop : Nat) (remaining : List Nat)

structure State (C : Type) where
  point : Point
  stack : List Frame
  cursor : Cursor C

abbrev Step (C : Type) := Node (State C) (Cursor C)

def leave (r : Region) : Point := .segment .chain r.tail r.stop

def returnPoint (a : Labels C) (f : Frame) (pos : Nat) : Point :=
  if pos = f.entered ∧ f.low = 0 then leave f.region
  else .group f.region (min f.high (a.last - pos + f.low + 1)) f.low

def finish (a : Labels C) (s : Cursor C) : List Frame → Step C
  | [] => .accept s
  | f :: fs =>
    .jump ⟨returnPoint a f s.pos, fs, a.close f.region.pc f.entered s⟩

def advance (next stop : Nat) (fs : List Frame) (c : C) : List Nat → Step C
  | [] => .reject
  | [i] => .jump ⟨.segment .chain next stop, fs, ⟨i, c⟩⟩
  | i :: j :: rest => .jump ⟨.probe next stop (j :: rest), fs, ⟨i, c⟩⟩

def groupStep (a : Labels C) (peak : Nat) (r : Region) (hi lo : Nat)
    (fs : List Frame) (s : Cursor C) : Step C :=
  let exit : State C := ⟨leave r, fs, s⟩
  let enter : State C := ⟨.segment .expression r.inside r.closeAt,
      ⟨r, hi - 1, lo - 1, s.pos⟩ :: fs, s⟩
  if hi < lo then .reject
  else if hi = 0 then .jump exit
  else if peak ≤ fs.length then .reject
  else if 0 < lo then .jump enter
  else match a.priority r.closeAt with
    | .lazy => .fork exit enter
    | .greedy => .fork enter exit

/-- Cases correspond to Branch_Rule, Finish_Rule, Atomic_Rule,
Open_Rule, Group_Rule and Probe_Rule. Both children of a fork are
constructed from the original state. -/
def expand (a : Labels C) (d : Tape) (peak : Nat) (z : State C) : Step C :=
  let fs := z.stack
  let s := z.cursor
  match z.point with
  | .segment .expression pc stop =>
    let bar := cut d pc stop
    let first : State C := ⟨.segment .chain pc bar, fs, s⟩
    if bar = stop then .jump first
    else .fork first ⟨.segment .expression (bar + 1) stop, fs, s⟩
  | .segment .chain pc stop =>
    if pc ≥ stop then finish a s fs else
      let t := d.decode pc
      let rest := next pc stop t
      match t.kind with
      | .other => advance rest stop fs s.captures (offsets a pc s)
      | .opening =>
        let closeAt := delimiter d.decode stop .closing rest 0
        if closeAt < rest ∨ stop ≤ closeAt then .reject else
          let r : Region := ⟨pc, rest, closeAt, next closeAt stop (d.decode closeAt), stop⟩
          .jump ⟨.group r (a.budget closeAt s) (a.low closeAt), fs, s⟩
      | .bar | .closing => .reject
  | .group r hi lo => groupStep a peak r hi lo fs s
  | .probe pc stop remaining =>
    let first : State C := ⟨.segment .chain pc stop, fs, s⟩
    match remaining with
    | [] => .jump first
    | i :: rest => .fork first ⟨.probe pc stop rest, fs, ⟨i, s.captures⟩⟩

/-- Interpret any stack of suspended group repetitions as a continuation. -/
def pending (a : Labels C) (d : Tape) (peak : Nat) : List Frame → Cont C
  | [] => some
  | f :: fs => fun t =>
    let room := peak - fs.length
    let r := f.region
    let tail := eval a d room .chain r.tail r.stop (pending a d peak fs)
    let body := eval a d (room - 1) .expression r.inside r.closeAt
    let u := a.close r.pc f.entered t
    if t.pos = f.entered ∧ f.low = 0 then tail u
    else iterate a r.pc r.closeAt room body tail
      (min f.high (a.last - t.pos + f.low + 1)) f.low u

def value (a : Labels C) (d : Tape) (peak : Nat) (z : State C) : Option (Cursor C) :=
  let room := peak - z.stack.length
  let k := pending a d peak z.stack
  match z.point with
  | .segment p pc stop => eval a d room p pc stop k z.cursor
  | .group r hi lo =>
    iterate a r.pc r.closeAt room (eval a d (room - 1) .expression r.inside r.closeAt)
      (eval a d room .chain r.tail r.stop k) hi lo z.cursor
  | .probe pc stop rest =>
    (z.cursor.pos :: rest).findSome? fun i =>
      eval a d room .chain pc stop k ⟨i, z.cursor.captures⟩

private theorem finish_value (a : Labels C) (d : Tape) (peak : Nat)
    (s : Cursor C) (fs : List Frame) :
    pending a d peak fs s = (finish a s fs).select (value a d peak) := by
  cases fs with
  | nil => rfl
  | cons f fs =>
    simp only [pending, finish, Node.select, returnPoint]
    split <;> rfl

private theorem advance_value (a : Labels C) (d : Tape) (peak pc stop : Nat)
    (fs : List Frame) (c : C) (options : List Nat) :
    options.findSome? (fun i =>
      eval a d (peak - fs.length) .chain pc stop (pending a d peak fs) ⟨i, c⟩) =
    (advance pc stop fs c options).select (value a d peak) := by
  match options with
  | [] => rfl
  | [_] =>
    simp only [advance, Node.select, value, List.findSome?_cons]
    split <;> simp_all
  | _ :: _ :: _ => rfl

private theorem group_value (a : Labels C) (d : Tape) (peak : Nat) (r : Region)
    (hi lo : Nat) (fs : List Frame) (s : Cursor C) :
    value a d peak ⟨.group r hi lo, fs, s⟩ =
      (groupStep a peak r hi lo fs s).select (value a d peak) := by
  cases hi with
  | zero =>
    by_cases low : lo = 0
    · subst lo
      simp only [value, iterate, groupStep, Nat.lt_irrefl, ↓reduceIte]
      rfl
    · have below : 0 < lo := by omega
      simp [value, iterate, groupStep, below, low, Node.select]
  | succ hi =>
    have sub : peak - (fs.length + 1) = peak - fs.length - 1 := by omega
    simp only [value, iterate, groupStep, Nat.succ_ne_zero, ↓reduceIte, Nat.sub_eq_zero_iff_le]
    by_cases bad : hi+1 < lo
    · simp [bad, Node.select]
    by_cases full : peak ≤ fs.length
    · simp [bad, full, Node.select]
    simp only [bad, full, or_self, ↓reduceIte, decideCopy]
    split
    · simp only [Node.select, value, pending, List.length_cons, sub, Nat.add_sub_cancel, Nat.sub_eq_zero_iff_le]
    · cases pr : a.priority r.closeAt <;>
        simp only [Node.select, value, pending, List.length_cons, sub, Nat.add_sub_cancel, Nat.sub_eq_zero_iff_le, leave]

theorem frame_equation (a : Labels C) (d : Tape) (peak : Nat) (z : State C) :
    value a d peak z = (expand a d peak z).select (value a d peak) := by
  rcases z with ⟨pt, fs, s⟩
  cases pt with
  | group r hi lo => exact group_value a d peak r hi lo fs s
  | probe pc stop rest =>
    cases rest with
    | nil =>
      simp only [value, List.findSome?_cons, expand, Node.select]
      split <;> simp_all
    | cons i rest =>
      simp only [expand, Node.select, value, List.findSome?_cons, Option.orElse_eq_or]
      cases eval a d (peak - fs.length) .chain pc stop (pending a d peak fs) s <;> rfl
  | segment mode pc stop =>
    cases mode with
    | expression =>
      simp only [expand, value]
      rw [eval]
      dsimp only
      split <;> rfl
    | chain =>
      simp only [expand, value]
      rw [eval]
      split
      · exact finish_value a d peak s fs
      · cases tag : (d.decode pc).kind with
        | other =>
          simp only [tag]
          exact advance_value a d peak _ stop fs s.captures _
        | opening =>
          simp only [tag]
          split <;> rfl
        | bar | closing => simp only [tag, Node.select]

end Regpat.Machine
