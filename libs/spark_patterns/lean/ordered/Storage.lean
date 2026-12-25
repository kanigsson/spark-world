import Offsets

/-! Structural control transfers for ordered search. Ignore byte tests,
capture effects, counts and branch priority. Both sides of every choice
must fit, whether or not that side will be taken on this input. -/

namespace Regpat.Segments

variable {xs ys : Code} {h : Nat} {o c bar : Token}

/-- The split obtained from Find necessarily separates a single branch
from the remaining alternatives at the same nesting level. -/
theorem bar_parts (g : Grammar (xs ++ bar :: ys) h)
    (stop : find .alternative 0 (xs ++ bar :: ys) = bytes xs) :
    ∃ j k, bar.kind = .bar ∧ Branch xs j ∧ Grammar ys k ∧ h = max j k := by
  rcases alternative_split g with one | ⟨left, b, right, j, k, eq, op, first, rest, size⟩
  · rw [one.no_bar] at stop
    exact False.elim ((Nat.ne_of_lt (prefix_lt xs bar ys)) stop.symm)
  · have offset := first.first_bar op right
    rw [← eq] at offset
    obtain ⟨rfl, same⟩ := prefix_unique eq (stop.symm.trans offset)
    obtain ⟨rfl, rfl⟩ := List.cons.inj same
    exact ⟨j, k, op, first, rest, size⟩

theorem close_parts (g : Grammar (o :: (xs ++ c :: ys)) h) (op : o.kind = .opening)
    (stop : find .closing 0 (xs ++ c :: ys) = bytes xs) :
    ∃ j k, c.kind = .closing ∧ Grammar xs j ∧ Grammar ys k ∧ h = max (j + 1) k := by
  obtain ⟨body, b, tail, j, k, eq, cl, inner, rest, size, offset⟩ := group_split g op
  obtain ⟨rfl, same⟩ := prefix_unique eq (stop.symm.trans offset)
  obtain ⟨rfl, rfl⟩ := List.cons.inj same
  exact ⟨j, k, cl, inner, rest, size⟩

structure Frame where
  again : Code
  tail : Code

abbrev Stack := List Frame

/-- Only entering a body pushes. Repetition and continuation both pop
first. Choosing either side of a bar preserves the original stack. -/
inductive Move : Code → Stack → Code → Stack → Prop where
  | atom {t : Token} {rest stack} (op : t.kind = .other) :
      Move (t :: rest) stack rest stack
  | split {left right bar next stack}
      (stop : find .alternative 0 (left ++ bar :: right) = bytes left)
      (side : next = left ∨ next = right) :
      Move (left ++ bar :: right) stack next stack
  | enter {o : Token} {body c tail stack} (op : o.kind = .opening)
      (stop : find .closing 0 (body ++ c :: tail) = bytes body) :
      Move (o :: (body ++ c :: tail)) stack body (⟨o :: (body ++ c :: tail), tail⟩ :: stack)
  | skipBody {o : Token} {body c tail stack} (op : o.kind = .opening)
      (stop : find .closing 0 (body ++ c :: tail) = bytes body) :
      Move (o :: (body ++ c :: tail)) stack tail stack
  | resume {f : Frame} {stack next} (target : next = f.again ∨ next = f.tail) :
      Move [] (f :: stack) next stack

inductive Reachable (root : Code) : Code → Stack → Prop where
  | start : Reachable root root []
  | step {before after s t} : Reachable root before s → Move before s after t →
      Reachable root after t

private def Room (cap : Nat) (stack : Stack) (code : Code) : Prop :=
  ∃ height, Grammar code height ∧ stack.length + height ≤ cap

/-- Each saved continuation has room for either resumption at its own
outer stack depth. This is preserved across any number of retries. -/
private inductive Saved (cap : Nat) : Stack → Prop where
  | nil : Saved cap []
  | push {f : Frame} {stack} : Room cap stack f.again → Room cap stack f.tail →
      Saved cap stack → Saved cap (f :: stack)

variable {input : Code} {s t : Stack} {cap : Nat}

private theorem preserves (move : Move xs s ys t)
    (room : Room cap s xs) (saved : Saved cap s) :
    Room cap t ys ∧ Saved cap t := by
  obtain ⟨height, g, fits⟩ := room
  cases move with
  | atom op =>
    cases g with
    | plain _ rest => exact ⟨⟨_, rest, fits⟩, saved⟩
    | group openTag _ _ _ => simp [op] at openTag
  | split stop side =>
    obtain ⟨_, _, _, left, right, rfl⟩ := bar_parts g stop
    rcases side with rfl | rfl
    · exact ⟨⟨_, left.grammar, by omega⟩, saved⟩
    · exact ⟨⟨_, right, by omega⟩, saved⟩
  | enter op stop =>
    obtain ⟨_, _, _, inner, tail, rfl⟩ := close_parts g op stop
    exact ⟨⟨_, inner, by simp; omega⟩,
           .push ⟨_, g, fits⟩ ⟨_, tail, by omega⟩ saved⟩
  | skipBody op stop =>
    obtain ⟨_, _, _, _, tail, rfl⟩ := close_parts g op stop
    exact ⟨⟨_, tail, by omega⟩, saved⟩
  | resume target =>
    cases saved with
    | push again tail outer =>
      rcases target with rfl | rfl
      · exact ⟨again, outer⟩
      · exact ⟨tail, outer⟩

/-- At every reachable point, the stored frames and the entire nesting
height still possible in the current interval fit the scanner's peak. -/
theorem peak_suffices (ok : scan input 0 0 = some (0, cap)) (path : Reachable input xs s) :
    ∃ height, Grammar xs height ∧ s.length + height ≤ cap := by
  suffices Room cap s xs ∧ Saved cap s from this.1
  induction path with
  | start => exact ⟨⟨cap, scan_grammar.mp ok, by simp⟩, .nil⟩
  | step _ move ih => exact preserves move ih.1 ih.2

theorem can_enter (ok : scan input 0 0 = some (0, cap))
    (path : Reachable input (o :: xs) s) (op : o.kind = .opening) :
    s.length < cap := by
  obtain ⟨_, g, fits⟩ := peak_suffices ok path
  obtain ⟨_, _, _, _, _, _, _, _, _, rfl, _⟩ := group_split g op
  omega

end Regpat.Segments
