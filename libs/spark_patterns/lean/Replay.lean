import SequencesProof
import Transfer

/-! Executable check of both matching engines. The child Ada
test supplies labels and expected answers. Its Regpat events are a full
preorder traversal *including* branches skipped after a successful hit.
This is test code. Neither proof imports it. -/

open Regpat Regpat.Source Regpat.Machine

abbrev Trace := Except String
abbrev Fields := List Nat

def fields (s : String) : Trace Fields :=
  ((s.splitOn " ").filter (· != "")).mapM fun n =>
    match n.toNat? with
    | some i => pure i
    | none => throw s!"invalid field {n}"

def whole : Fields → Trace (Glushkov.Symbol Nat)
  | k :: m :: letters => do
    let q : Glushkov.Multiplier ← match m with
      | 0 => pure .once
      | 1 => pure .maybe
      | 2 => pure .star
      | 3 => pure .plus
      | _ => throw "unknown multiplier"
    match k with
    | 0 => pure (.letter (letters.contains ·) q)
    | 1 => pure .opening
    | 2 => pure .bar
    | 3 => pure (.close q)
    | _ => throw "unknown symbol"
  | _ => throw "incomplete symbol"

-- The trace gives each letter predicate on the input bytes. Expand the
-- same predicate for the finite sequence model, retaining group repeats.
def sequenceToken (s : Glushkov.Symbol Nat) : Ada.Regexp_Sequences.Token :=
  let repeatOf : Glushkov.Multiplier → Ada.Regexp_Syntax.Multiplier
    | .once => .Once'
    | .maybe => .Maybe'
    | .star => .Star'
    | .plus => .Plus'
  match s with
  | .letter f q => ⟨.Letter', repeatOf q, List.ofFn fun i : Fin 256 => f i.val⟩
  | .opening => ⟨.Open', .Once', []⟩
  | .bar => ⟨.Bar', .Once', []⟩
  | .close q => ⟨.Close', repeatOf q, []⟩

structure Entry where
  pc : Nat
  token : Segments.Token
  ref : Bool
  arg : Nat
  lo : Nat
  hi : Nat
  lazy : Bool
  size : Nat
  successes : Fields

def entry : Fields → Trace Entry
  | pc :: (size+1) :: k :: arg :: lo :: hi :: dir :: n :: accepts => do
    let tag : Segments.Kind ← match k with
      | 0 | 4 => pure .other
      | 1 => pure .opening
      | 2 => pure .closing
      | 3 => pure .bar
      | _ => throw "unknown opcode"
    if hi < lo ∨ hi > 32768 then throw "invalid interval"
    return ⟨pc, ⟨tag, size + 1, by omega⟩, k == 4, arg, lo, hi, dir == 1, n, accepts⟩
  | _ => throw "incomplete instruction"

abbrev Regs := List (Nat × Nat)

def saved (t : Entry) (c : Regs) : Nat × Nat :=
  c[t.arg - 1]?.getD (1, 0)

def width (t : Entry) (c : Regs) : Nat :=
  let (a,b) := saved t c
  if t.ref then b - a else t.size

def test (data : Fields) (t : Entry) (s : Cursor Regs) : Bool :=
  if t.ref then
    let (a,b) := saved t s.captures
    decide (a ≤ b ∧ b ≤ data.length) &&
      ((data.drop a).take (b - a) == (data.drop s.pos).take (b - a))
  else t.successes.contains s.pos

def labels (atPC : Nat → Entry) (data : Fields) (start stop : Nat) : Labels Regs where
  first := start
  last := stop
  priority i := if (atPC i).lazy then .lazy else .greedy
  low i := (atPC i).lo
  high i := if (atPC i).hi = 32768 then none else some (max (atPC i).lo (atPC i).hi)
  interval := by
    intro pc n h
    split at h <;> simp_all <;> omega
  width i := width (atPC i)
  accepts i s := decide (s.pos + width (atPC i) s.captures ≤ stop) && test data (atPC i) s
  fits := by
    intro pc s _ h
    simp at h
    exact h.left
  save i pos t :=
    let k := (atPC i).arg
    if k = 0 then t.captures else t.captures.set (k - 1) (pos, t.pos)

def project (base bound i : Nat) (s : Cursor Regs) : Fields :=
  ((i,s.pos) :: s.captures).flatMap fun (lo,hi) =>
    if lo ≤ hi ∧ lo ≤ bound then [base + lo, base + hi - 1] else [0,0]

structure Walk where
  atPC : Nat → Entry
  a : Labels Regs
  d : Tape
  peak : Nat
  todo : List (State Regs)

def ordered (header data result : Fields) (code : List Entry) : Trace Walk := do
  let [start,stop,used,peak,count,base,bound,bars] := header | throw "bad Regpat header"
  let tokens := code.map (·.token)
  if Segments.scan tokens 0 0 != some (0,peak) then throw "peak mismatch"
  let mut pc := 0
  for t in code do
    if t.pc != pc then throw "address mismatch"
    if t.token.kind == .bar && (bars != 1 || t.token.cost != 1) then throw "bad bar"
    pc := pc + t.token.cost
  if pc != used then throw "length mismatch"
  let fallback : Entry := ⟨0, ⟨.other,1,by decide⟩, false,0,1,1,false,0,[]⟩
  let atPC := fun i => (code.find? (·.pc == i)).getD fallback
  let a := labels atPC data start stop
  let d : Tape := ⟨fun i => (atPC i).token, bars == 1⟩
  let init := List.replicate count (1,0)
  let found := search a d used peak init (project base bound) (List.replicate (2*(count+1)) 0) bound
  if found != result then throw s!"Regpat answer {found} differs from {result}"
  let trials := List.range' start (min stop bound + 1 - start)
  return ⟨atPC,a,d,peak,trials.map fun i => ⟨.segment .expression 0 used, [], ⟨i,init⟩⟩⟩

def groupFields (w : Walk) (r : Region) (hi lo : Nat) : Fields :=
  [r.inside,r.closeAt,r.tail,r.stop,(w.atPC r.pc).arg,if (w.atPC r.closeAt).lazy then 1 else 0,hi,lo]

def pointFields (w : Walk) (pos : Nat) : Point → Fields
  | .segment .expression pc stop => [0,pc,stop]
  | .segment .chain pc stop => [1,pc,stop]
  | .group r hi lo => 2 :: groupFields w r hi lo
  | .probe pc stop rest => [3,pc,stop,rest.getLast?.getD pos]

def step (w : Walk) (event frames registers : Fields) : Trace Walk := do
  let z :: todo := w.todo | throw "extra step"
  let (kind, next) := match expand w.a w.d w.peak z with
    | .reject => (0,todo)
    | .accept _ => (1,todo)
    | .jump t => (2,t :: todo)
    | .fork l r => (3,l :: r :: todo)
  let pos := z.cursor.pos
  let expected := kind :: pos :: pointFields w pos z.point
  match z.point with
  | .probe _ _ rest =>
    if event.dropLast != expected then throw s!"probe {expected}"
    let stride := event.getLast?.getD 0
    if stride = 0 then throw "zero stride"
    let goal := rest.getLast?.getD pos
    let steps := List.range' 1 ((pos - goal + (goal - pos)) / stride)
    if rest != steps.map (fun j => if pos < goal then pos + j*stride else pos - j*stride) then
      throw "probe offsets"
  | _ => if event != expected then throw s!"step {expected}"
  if frames != z.stack.flatMap (fun f => groupFields w f.region f.high f.low ++ [f.entered]) then
    throw "frame mismatch"
  if registers != z.cursor.captures.flatMap (fun (lo,hi) => [lo,hi]) then throw "capture mismatch"
  return { w with todo := next }

def record (w : Option Walk) (line : String) : Trace (Option Walk) := do
  let parts ← ((line.drop 1).toString.splitOn "|").mapM fields
  match line.front, parts with
  | 'R', [hit] :: data :: symbols =>
    let code ← symbols.mapM whole
    if Glushkov.language code data != (hit == 1) then throw "Regexp answer differs"
    let bytes ← data.mapM fun x =>
      if h : x < 256 then pure (⟨x, h⟩ : Fin 256) else throw "Regexp input outside byte range"
    if Ada.Regexp_Sequences.Language (code.map sequenceToken) bytes != (hit == 1)
    then throw "Sequence Regexp answer differs"
    return none
  | 'P', header :: data :: result :: program =>
    return some (← ordered header data result (← program.mapM entry))
  | ' ', [event, frames, registers] =>
    let some ctx := w | throw "step outside trial"
    let after ← step ctx event frames registers
    return if after.todo.isEmpty then none else some after
  | _, _ => throw "bad trace record"

def main : IO Unit := do
  let input ← IO.getStdin
  let mut walk := none
  let mut n := 0
  let mut p := 0
  let mut r := 0
  repeat
    let raw ← input.getLine
    if raw.isEmpty then break
    let line := raw.trimAsciiEnd.toString
    n := n+1
    if walk.isSome && line.front != ' ' then throw (IO.userError s!"truncated traversal before {n}")
    if line.front == 'R' then r := r+1
    if line.front == 'P' then p := p+1
    match record walk line with
    | .error msg => throw (IO.userError s!"line {n}: {msg} at {line}")
    | .ok next => walk := next
  if walk.isSome || r == 0 || p == 0 || n == r+p then throw (IO.userError "missing trace data")
  IO.println s!"Replayed {r} Regexp answers, {p} Regpat answers and {n-r-p} Regpat steps"
