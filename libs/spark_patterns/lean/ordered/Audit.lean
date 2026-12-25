import Scan
import Atoms
import Storage
import Groups
import Transfer

/-! Small closed examples. All offsets and capture lengths are zero-based. -/

namespace Regpat

private def initial : Cursor Nat := ⟨0, 0⟩

private def literal (text : List Char) (c : Char) : Atom Nat :=
  fun s => if text[s.pos]? = some c then some 1 else none

private def finalByte (text : List Char) (c : Char) (s : Cursor Nat) : Tree Nat :=
  if text[s.pos]? = some c ∧ s.pos + 1 = text.length then .hit s.pos else .fail

-- ^a{1,2}?b$ on aaab. Counting two more copies after the mandatory one
-- would try the illegal endpoint 3 and incorrectly match.
example :
    let text := ['a', 'a', 'a', 'b']
    let test := fun p hi => stride p (literal text 'a') 1 1 hi initial (finalByte text 'b')
    test .lazy 2 = none ∧ test .greedy 2 = none ∧ test .lazy (1 + 2) = some 3 := by
  decide

-- ^a*?a$ on aa. The failed suffix at offset zero must not consume input
-- for the next attempt. Skipping the middle endpoint loses the only match.
example :
    let text := ['a', 'a']
    let k := finalByte text 'a'
    stride .lazy (literal text 'a') 1 0 2 initial k = some 1 ∧
      [0, 2].findSome? (fun i => (k (initial.move i)).dfs) = none := by
  decide

-- ^(a*?)(a*)$ and ^(a*)(a*)$ on aa. Both accept, with different captures.
private def rest (s : Cursor Nat) : Tree (Nat × Nat) :=
  stepwise .greedy (literal ['a', 'a'] 'a') 0 2 s
    (fun t => if t.pos = 2 then .hit (s.pos, t.pos - s.pos) else .fail)

example :
    let test := fun p => stride p (literal ['a', 'a'] 'a') 1 0 2 initial rest
    test .lazy = some (0, 2) ∧ test .greedy = some (2, 0) := by
  decide

-- ^(a|aa)b$ on aab. Committing to the first inner result loses the
-- second path and the correct capture length.
private def alternatives (s : Cursor Nat) : Tree (Cursor Nat) :=
  .choice (.hit (s.move 1)) (.hit (s.move 2))

private def capture (entry out : Cursor Nat) : Cursor Nat :=
  { out with captures := out.pos - entry.pos }

private def closeSuffix (s : Cursor Nat) : Tree Nat :=
  if s.pos = 2 then .hit s.captures else .fail

example :
    (group alternatives capture closeSuffix initial).dfs = some 2 ∧
    ((alternatives initial).dfs.bind fun s => (closeSuffix (capture initial s)).dfs) = none := by
  decide

-- A successful zero-width assertion can meet any positive minimum.
-- A failed assertion can be skipped only when the minimum is zero.
example :
    let test := fun a lo => stride .greedy a 0 lo 7 initial (fun s => .hit s.pos)
    test (fun _ => some 0) 3 = some 0 ∧
    test (fun _ => none) 3 = none ∧ test (fun _ => none) 0 = some 0 := by
  decide

-- A three-byte backreference has the same saved width at every trial.
-- An unmet lower bound yields no candidates in either direction.
example :
    choices .lazy 7 2 4 3 true = [13, 16, 19] ∧
    choices .greedy 7 2 4 3 true = [19, 16, 13] ∧
    choices .greedy 7 2 1 3 true = [] := by
  decide

-- A nullable group can affect captures. Ignore unbounded surplus
-- budget on the mandatory path. On the optional path, greedy attempts
-- the group once and lazy can select the untouched captures.
example :
    let body : Cursor Nat → Tree (Cursor Nat) :=
      fun s => .hit {s with captures := s.captures + 1}
    let test := fun p lo hi => (repeatGroup p body (fun s => .hit s.captures) hi lo initial).dfs
    test .greedy 2 5 = some 2 ∧ test .greedy 0 1 = some 1 ∧
    test .lazy 0 1 = some 0 := by
  decide

namespace Segments

private def token (op : Kind) (extra : Nat := 0) : Token :=
  ⟨op, extra + 1, Nat.succ_pos _⟩

-- (([x]|){2}|a)| with two-byte opens, a class bitmap and a quantified
-- inner close. Only the last bar splits the outer alternatives.
private def nested : Code :=
  [token .opening 1, token .opening 1, token .other 32, token .bar, token .closing 5,
   token .bar, token .other, token .closing, token .bar]

example : scan nested 0 0 = some (0, 2) ∧ find .alternative 0 nested = 47 ∧
    find .closing 0 nested.tail = 44 ∧ find .alternative 0 nested.tail = 42 := by
  decide

-- Empty sides of a bar, unmatched close, unfinished open.
example : scan [token .bar] 0 0 = some (0, 0) ∧ find .alternative 0 [token .bar] = 0 ∧
    scan [token .closing, token .opening] 0 0 = none ∧
    scan [token .opening] 0 0 = some (1, 1) := by
  decide

end Segments
end Regpat

#print axioms Regpat.Tree.dfs_first
#print axioms Regpat.Tree.rollback
#print axioms Regpat.Tree.bind_results
#print axioms Regpat.Tree.bind_first
#print axioms Regpat.group_first
#print axioms Regpat.execution_first
#print axioms Regpat.mem_indices
#print axioms Regpat.probe_priority
#print axioms Regpat.count_exact
#print axioms Regpat.endpoint_preserves
#print axioms Regpat.empty_once
#print axioms Regpat.atomic_first
#print axioms Regpat.atomic_priority
#print axioms Regpat.same_failure
#print axioms Regpat.fixed_endpoint
#print axioms Regpat.count_split
#print axioms Regpat.count_stops
#print axioms Regpat.stride_first
#print axioms Regpat.count_fits
#print axioms Regpat.unlimited_first
#print axioms Regpat.assertion_first
#print axioms Regpat.greedy_count_exact
#print axioms Regpat.greedy_count_first
#print axioms Regpat.progression_eq
#print axioms Regpat.try_endpoints_eq
#print axioms Regpat.choices_first
#print axioms Regpat.skip_block
#print axioms Regpat.first_byte
#print axioms Regpat.earliest_start
#print axioms Regpat.answer_first
#print axioms Regpat.try_from_first
#print axioms Regpat.group_budget
#print axioms Regpat.capped_eq
#print axioms Regpat.Segments.scan_grammar
#print axioms Regpat.Segments.group_split
#print axioms Regpat.Segments.alternative_split
#print axioms Regpat.Segments.Branch.first_bar
#print axioms Regpat.Segments.Branch.no_bar
#print axioms Regpat.Segments.prefix_unique
#print axioms Regpat.Segments.Encoded.slice
#print axioms Regpat.Segments.Encoded.delimiter_eq
#print axioms Regpat.Segments.decoded_split
#print axioms Regpat.Segments.alternative_cut
#print axioms Regpat.Segments.group_cut
#print axioms Regpat.Segments.bar_parts
#print axioms Regpat.Segments.close_parts
#print axioms Regpat.Segments.peak_suffices
#print axioms Regpat.Segments.can_enter
#print axioms Regpat.Source.read
#print axioms Regpat.Source.Reads.bounded
#print axioms Regpat.Machine.offsets_correct
#print axioms Regpat.Machine.iterate_correct
#print axioms Regpat.Machine.evaluation
#print axioms Regpat.Machine.trial_correct
#print axioms Regpat.Machine.search_correct
#print axioms Regpat.Machine.compiled_search
#print axioms Regpat.Machine.frame_equation
#print axioms Regpat.Machine.transfer
#print axioms Regpat.Machine.verified_search
