import Init

/-! The structural grammar after lexical scanning. Tokens include their
encoded sizes. A class or escaped punctuation is one ordinary token. -/

namespace Regpat.Segments

inductive Kind where
  | opening
  | closing
  | bar
  | other
  deriving DecidableEq

structure Token where
  kind : Kind
  cost : Nat
  positive : 0 < cost

abbrev Code := List Token

/-- The second index is structural nesting height. A bar is admissible
anywhere an ordinary token can occur, including beside an empty branch. -/
inductive Grammar : Code → Nat → Prop where
  | nil : Grammar [] 0
  | plain {t : Token} {xs h} (tag : t.kind = .other ∨ t.kind = .bar)
      (tail : Grammar xs h) : Grammar (t :: xs) h
  | group {o c : Token} {xs ys h k} (op : o.kind = .opening) (cl : c.kind = .closing)
      (body : Grammar xs h) (tail : Grammar ys k) :
      Grammar (o :: (xs ++ c :: ys)) (max (h + 1) k)

variable {xs ys : Code} {h k d peak : Nat}

theorem Grammar.append (a : Grammar xs h) (b : Grammar ys k) :
    Grammar (xs ++ ys) (max h k) := by
  induction a with
  | nil => simpa using b
  | plain tag _ ih => exact .plain tag ih
  | group op cl body _ _ ih =>
    simp only [List.cons_append, List.append_assoc, Nat.max_assoc]
    exact .group op cl body ih

/-- Iterate the depth and peak fields of Scan. Underflow rejects at once.
A completed token stream must additionally have final depth zero. -/
def scan : Code → Nat → Nat → Option (Nat × Nat)
  | [], depth, high => some (depth, high)
  | t :: ts, depth, high =>
    match t.kind with
    | .opening => scan ts (depth + 1) (max high (depth + 1))
    | .closing =>
      match depth with
      | 0 => none
      | d + 1 => scan ts d high
    | .bar | .other => scan ts depth high

theorem Grammar.scan_append (g : Grammar xs h) (rest : Code)
    (depth high : Nat) (reached : depth ≤ high) :
    scan (xs ++ rest) depth high = scan rest depth (max high (depth + h)) := by
  induction g generalizing rest depth high with
  | nil => simp [Nat.max_eq_left reached]
  | plain tag _ ih =>
    rcases tag with eq | eq <;> simpa [scan, eq] using ih rest depth high reached
  | group op cl _ _ body tail =>
    simp only [List.cons_append, List.append_assoc, scan, op]
    rw [body _ _ _ (by omega)]
    simp only [scan, cl]
    rw [tail _ _ _ (by omega)]
    congr 1
    omega

theorem Grammar.scan_zero (g : Grammar xs h) : scan xs 0 0 = some (0, h) := by
  simpa [scan] using g.scan_append [] 0 0 (by decide)

theorem Grammar.unique (a : Grammar xs h) (b : Grammar xs k) : h = k := by
  have eq := a.scan_zero.symm.trans b.scan_zero
  simpa using eq

/-- A suffix starting at depth d must finish d enclosing groups. -/
private inductive Pending : Nat → Code → Prop where
  | finished {xs : Code} {h : Nat} : Grammar xs h → Pending 0 xs
  | waiting {t : Token} {xs ys : Code} {h d : Nat} : Grammar xs h → t.kind = .closing →
      Pending d ys → Pending (d + 1) (xs ++ t :: ys)

private theorem Pending.prepend (a : Grammar xs h) (b : Pending d ys) :
    Pending d (xs ++ ys) := by
  cases b with
  | finished g => exact .finished (a.append g)
  | waiting g close tail =>
    rw [← List.append_assoc]
    exact .waiting (a.append g) close tail

private theorem pending_of_scan (ok : scan xs d peak = some (0, h)) : Pending d xs := by
  induction xs generalizing d peak with
  | nil =>
    simp [scan] at ok
    rw [ok.1]
    exact .finished .nil
  | cons t ts ih =>
    cases tag : t.kind with
    | other | bar =>
      have tail := ih (d := d) (peak := peak) (by simpa [scan, tag] using ok)
      exact Pending.prepend (Grammar.plain (t := t) (by simp [tag]) .nil) tail
    | closing =>
      cases d with
      | zero => simp [scan, tag] at ok
      | succ d =>
        have tail := ih (d := d) (peak := peak) (by simpa [scan, tag] using ok)
        exact .waiting .nil tag tail
    | opening =>
      have inner := ih (d := d + 1) (peak := max peak (d + 1))
        (by simpa [scan, tag] using ok)
      cases inner with
      | waiting body close tail =>
        simpa using Pending.prepend (Grammar.group tag close body .nil) tail

/-- The iterative scanner recognizes precisely the structural grammar and
its maximum live depth is the exact nesting height. -/
theorem scan_grammar : scan xs 0 0 = some (0, h) ↔ Grammar xs h := by
  refine ⟨fun ok => ?_, Grammar.scan_zero⟩
  cases pending_of_scan ok with
  | finished g =>
    have eq := g.scan_zero.symm.trans ok
    simp at eq
    exact eq ▸ g

end Regpat.Segments
