import Grammar

/-! The first delimiter under the segment scanner's nesting rules.
All offsets below count encoded bytes, including the sizes of nested
opening and closing instructions. -/

namespace Regpat.Segments

inductive Target where
  | alternative
  | closing
  deriving DecidableEq

def bytes : Code → Nat
  | [] => 0
  | t :: rest => t.cost + bytes rest

theorem bytes_append (xs ys : Code) : bytes (xs ++ ys) = bytes xs + bytes ys := by
  induction xs <;> simp_all [bytes, Nat.add_assoc]

def delimits (op : Kind) (depth : Nat) (mode : Target) : Bool :=
  depth == 0 && (op == .closing || (mode == .alternative && op == .bar))

def nesting (op : Kind) (depth : Nat) : Nat :=
  match op with
  | .opening => depth + 1
  | .closing => depth - 1
  | _ => depth

def find (mode : Target) : Nat → Code → Nat
  | _, [] => 0
  | depth, t :: rest =>
    if delimits t.kind depth mode then 0
    else t.cost + find mode (nesting t.kind depth) rest

variable {xs ys : Code} {h k : Nat} {o c bar : Token}

/-- A complete expression has no unmatched close. Its bars are invisible
inside any surrounding group, even in alternative mode. -/
theorem Grammar.through (g : Grammar xs h) (mode : Target) (depth : Nat)
    (hidden : mode = .closing ∨ 0 < depth) (suffix : Code) :
    find mode depth (xs ++ suffix) = bytes xs + find mode depth suffix := by
  induction g generalizing depth suffix with
  | nil => simp [bytes]
  | @plain t _ _ tag _ ih =>
    have skip : delimits t.kind depth mode = false := by
      have blocked : mode = .closing ∨ depth ≠ 0 := hidden.imp_right Nat.ne_of_gt
      rcases tag with op | op <;> rcases blocked with eq | eq <;>
        simp [delimits, op, eq]
    have same : nesting t.kind depth = depth := by
      rcases tag with op | op <;> simp [nesting, op]
    simp [find, skip, same, bytes, ih depth hidden suffix, Nat.add_assoc]
  | group op cl _ _ body tail =>
    simp only [List.cons_append, List.append_assoc, bytes, bytes_append]
    simp [find, delimits, nesting, op]
    rw [body _ (.inr (Nat.succ_pos _))]
    simp [find, delimits, nesting, cl, tail depth hidden suffix, Nat.add_assoc]

theorem matching_close (inside : Grammar xs h) (close : c.kind = .closing) (tail : Code) :
    find .closing 0 (xs ++ c :: tail) = bytes xs := by
  rw [inside.through .closing 0 (.inl rfl)]
  simp [find, delimits, close]

/-- Starting immediately after an opening finds exactly its structural
closing instruction, even with nested alternatives and empty branches. -/
theorem group_split (whole : Grammar (o :: xs) h) (op : o.kind = .opening) :
    ∃ body c tail j k, xs = body ++ c :: tail ∧ c.kind = .closing ∧
      Grammar body j ∧ Grammar tail k ∧ h = max (j + 1) k ∧
      find .closing 0 xs = bytes body := by
  cases whole with
  | plain tag _ => simp [op] at tag
  | group _ cl body tail => exact ⟨_, _, _, _, _, rfl, cl, body, tail, rfl, matching_close body cl _⟩

/-- One branch has no outer bars. Nested groups may contain arbitrary
expressions. This grammar recognizes the empty branch too. -/
inductive Branch : Code → Nat → Prop where
  | nil : Branch [] 0
  | plain {t : Token} {xs : Code} {h : Nat} :
      t.kind = .other → Branch xs h → Branch (t :: xs) h
  | group {o c : Token} {xs ys : Code} {h k : Nat} :
      o.kind = .opening → c.kind = .closing → Grammar xs h → Branch ys k →
      Branch (o :: (xs ++ c :: ys)) (max (h + 1) k)

theorem Branch.grammar (b : Branch xs h) : Grammar xs h := by
  induction b with
  | nil => exact .nil
  | plain tag _ ih => exact .plain (.inl tag) ih
  | group op cl body _ ih => exact .group op cl body ih

theorem Branch.through (b : Branch xs h) (suffix : Code) :
    find .alternative 0 (xs ++ suffix) = bytes xs + find .alternative 0 suffix := by
  induction b with
  | nil => simp [bytes]
  | plain tag _ ih => simp [find, delimits, nesting, tag, bytes, ih, Nat.add_assoc]
  | group op cl body _ ih =>
    simp only [List.cons_append, List.append_assoc, bytes, bytes_append]
    simp [find, delimits, nesting, op]
    rw [body.through .alternative 1 (.inr (by decide))]
    simp [find, delimits, nesting, cl, ih, Nat.add_assoc]

theorem Branch.no_bar (b : Branch xs h) : find .alternative 0 xs = bytes xs := by
  simpa [find] using b.through []

theorem Branch.first_bar (b : Branch xs h) (tag : bar.kind = .bar) (tail : Code) :
    find .alternative 0 (xs ++ bar :: tail) = bytes xs := by
  rw [b.through]
  simp [find, delimits, tag]

/-- Every valid expression is one branch or has a unique first
top-level bar separating that branch from a valid remaining expression. -/
theorem alternative_split (g : Grammar xs h) :
    Branch xs h ∨ ∃ left bar right j k, xs = left ++ bar :: right ∧
      bar.kind = .bar ∧ Branch left j ∧ Grammar right k ∧ h = max j k := by
  induction g with
  | nil => exact .inl .nil
  | plain tag tail ih =>
    rcases tag with op | op
    · rcases ih with b | ⟨left, bar, right, j, k, rfl, tag, b, g, rfl⟩
      · exact .inl (.plain op b)
      · exact .inr ⟨_ :: left, bar, right, j, k, rfl, tag, .plain op b, g, rfl⟩
    · exact .inr ⟨[], _, _, 0, _, rfl, op, .nil, tail, by simp⟩
  | @group o c xs ys a _ op cl body _ _ ih =>
    rcases ih with b | ⟨left, bar, right, j, k, rfl, tag, b, g, rfl⟩
    · exact .inl (.group op cl body b)
    · refine .inr ⟨o :: (xs ++ c :: left), bar, right, max (a + 1) j, k,
        ?_, tag, .group op cl body b, g, ?_⟩
      · simp
      · rw [Nat.max_assoc]

end Regpat.Segments
