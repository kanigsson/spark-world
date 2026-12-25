import Refine
import Scan

/-! From the scanned token grammar through bytecode execution to a
leftmost successful search with all capture registers. -/

namespace Regpat.Machine
open Segments Source

variable {C : Type} {d : Tape} {pc h : Nat} {xs ys : Code} {t : Token}

theorem Stored.cons (enc : Stored d pc (t :: xs)) :
    d.decode pc = t ∧ Stored d (pc + t.cost) xs := by
  refine ⟨?_, ?_, ?_⟩
  · simpa [bytes] using enc.1 [] t xs rfl
  · intro before b after eq
    rw [Nat.add_assoc, ← bytes]
    exact enc.1 (t :: before) b after (by simp [eq])
  · intro b mem
    exact enc.2 b (List.mem_cons_of_mem _ mem)

theorem Stored.split (enc : Stored d pc (xs ++ ys)) :
    Stored d pc xs ∧ Stored d (pc + bytes xs) ys := by
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩⟩
  · intro l b r eq
    exact enc.1 l b (r ++ ys) (by simp [eq])
  · intro b mem
    exact enc.2 b (List.mem_append_left _ mem)
  · intro l b r eq
    rw [Nat.add_assoc, ← bytes_append]
    exact enc.1 (xs ++ l) b r (by simp [eq])
  · intro b mem
    exact enc.2 b (List.mem_append_right _ mem)

/-- Addressing the byte after the first instruction never truncates it. -/
private theorem advance (pc : Nat) (t : Token) (xs : Code) :
    pc < pc + bytes (t :: xs) ∧ next pc (pc + bytes (t :: xs)) t = pc + t.cost := by
  have := t.positive
  simp only [next, bytes]
  omega

theorem evaluation (a : Labels C) {p : Form} {source : Language C}
    (r : Reads a p pc xs h source) (enc : Stored d pc xs) (room : Nat) (fits : h ≤ room) :
    Implements a (eval a d room p pc (pc + bytes xs)) source := by
  induction r generalizing room with
  | @single pc xs h f seq ih =>
    have b : Branch xs h := seq.shape
    have no : cut d pc (pc + bytes xs) = pc + bytes xs := by
      simp [cut, enc.1.delimiter_eq, b.no_bar]
    intro k s fit
    rw [eval]
    simp only [no, ↓reduceIte]
    exact ih enc room fits k s fit
  | @split pc xs ys h j f g bar tag seq alt left right =>
    have b : Branch xs h := seq.shape
    obtain ⟨first, rest⟩ := enc.split
    have others := rest.cons.2
    obtain ⟨enabled, one⟩ := rest.2 bar (by simp) tag
    obtain ⟨whereBar, inside, _, _⟩ := decoded_split enc.1 (b.first_bar tag ys)
    rw [whereBar] at inside
    have stop : pc + bytes (xs ++ bar :: ys) = pc + bytes xs + bar.cost + bytes ys := by
      simp [bytes_append, bytes, Nat.add_assoc]
    have cutAt : cut d pc (pc + bytes (xs ++ bar :: ys)) = pc + bytes xs := by
      rw [cut, ite_eq_left (And.intro enabled (by omega)), whereBar]
    intro k s fit
    rw [eval]
    simp only [cutAt, Nat.ne_of_lt inside, ↓reduceIte, Option.orElse_eq_or, select_choice]
    rw [left first room (by omega) k s fit, stop, ← one]
    rw [right others room (by omega) k s fit]
  | @empty pc =>
    intro k s fit
    rw [eval]
    simp [bytes]
  | @atom pc xs h f t tag seq ih =>
    obtain ⟨head, rest⟩ := enc.cons
    obtain ⟨has, after⟩ := advance pc t xs
    intro k s fit
    rw [eval]
    simp only [Nat.not_le_of_lt has, ↓reduceIte, head, tag, after]
    rw [offsets_correct a pc s (eval a d room .chain (pc + t.cost) (pc + bytes (t :: xs)) k),
        select_bind, bytes, ← Nat.add_assoc]
    apply select_congr
    intro u mem
    exact ih rest room fits k u (a.atom_bounded pc s fit u mem).2
  | @group pc xs ys h j f g o c op cl body tail inner after =>
    obtain ⟨head, rest⟩ := enc.cons
    obtain ⟨inside, more⟩ := rest.split
    obtain ⟨_, final⟩ := more.cons
    have grammar : Grammar xs h := body.shape
    obtain ⟨has, start⟩ := advance pc o (xs ++ c :: ys)
    obtain ⟨whereClose, inRange, _, nextPC⟩ :=
      decoded_split rest.1 (matching_close grammar cl ys)
    let stop := pc + o.cost + bytes (xs ++ c :: ys)
    let endPC := pc + o.cost + bytes xs
    have nextTail : next endPC stop (d.decode endPC) = endPC + c.cost := by
      rw [whereClose] at nextPC
      simpa [stop, endPC, bytes, bytes_append, Nat.add_assoc] using nextPC
    have endEq : stop = endPC + c.cost + bytes ys := by
      simp [stop, endPC, bytes_append, bytes, Nat.add_assoc]
    intro k s fit
    rw [eval]
    simp only [Nat.not_le_of_lt has, ↓reduceIte, head, op, start]
    simp only [bytes, ← Nat.add_assoc]
    rw [whereClose]
    have ok : ¬ (endPC < pc + o.cost ∨ stop ≤ endPC) := by
      unfold endPC stop
      omega
    rw [ite_eq_right ok, nextTail]
    have run := inner inside (room - 1) (by omega)
    have suffix : Implements a (eval a d room .chain (endPC + c.cost) stop) g := by
      rw [endEq]
      exact after final room (by omega)
    exact iterate_correct a pc endPC room (by omega) run body.bounded suffix k s fit

/-- A trial starts with all frame slots free and returns all captures
of the first accepting path. The quantifier covers every well-formed
source derivation, including repeated or nested empty subexpressions. -/
theorem trial_correct (a : Labels C) {source : Language C}
    (r : Reads a .expression pc xs h source) (enc : Stored d pc xs)
    (s : Cursor C) (inside : s.pos ≤ a.last) :
    eval a d h .expression pc (pc + bytes xs) some s = (source s).results.head? := by
  rw [evaluation a r enc h (Nat.le_refl _) some s inside, select_some]

def tryFrom {M : Type} (run : Nat → Option (Cursor C)) (project : Nat → Cursor C → M)
    (missing : M) (last base : Nat) : M :=
  if base > last then missing else
    match run base with
    | none => tryFrom run project missing last (base + 1)
    | some hit => project base hit
termination_by last + 1 - base
decreasing_by omega

def search {M : Type} (a : Labels C) (d : Tape) (used peak : Nat) (initial : C)
    (project : Nat → Cursor C → M) (missing : M) (maxStart : Nat) : M :=
  let run := fun i => eval a d peak .expression 0 used some ⟨i, initial⟩
  tryFrom run project missing (min a.last maxStart) a.first

/-- Choose the first success in order of start, then in grammar order.
The index limit only removes unrepresentable starts. Conversion to the
public result format happens after selection, even for an empty match. -/
theorem search_correct {M : Type} (a : Labels C) {source : Language C}
    (r : Reads a .expression 0 xs h source) (enc : Stored d 0 xs)
    (initial : C) (project : Nat → Cursor C → M) (missing : M) (maxStart : Nat) :
    search a d (bytes xs) h initial project missing maxStart =
    (projected (fun i => source ⟨i, initial⟩) project a.first (min a.last maxStart)).head?.getD
      missing := by
  unfold search
  dsimp only
  apply try_from_first (solve := fun i => eval a d h .expression 0 (bytes xs) some ⟨i, initial⟩)
  · intro i _ fit
    simpa only [Nat.zero_add] using trial_correct a r enc ⟨i, initial⟩ (by dsimp; omega)
  · intro i _
    rw [tryFrom]
    split
    · rfl
    · cases eval a d h .expression 0 (bytes xs) some ⟨i, initial⟩ <;> rfl

/-- The structural scan and compiled token correspondence are enough.
No source tree or hypothesis of success has to be provided by the client. -/
theorem compiled_search (a : Labels C) (enc : Stored d 0 xs)
    (ok : Segments.scan xs 0 0 = some (0, h)) :
    ∃ source, Reads a .expression 0 xs h source ∧ Bounded a.last source ∧
      ∀ (M : Type) (initial : C) (project : Nat → Cursor C → M) (missing : M) (bound : Nat),
        search a d (bytes xs) h initial project missing bound =
          (projected (fun i => source ⟨i, initial⟩) project a.first
            (min a.last bound)).head?.getD missing := by
  obtain ⟨f, proof⟩ := read a 0 .expression xs h (scan_grammar.mp ok)
  exact ⟨f, proof, proof.bounded, fun _ => search_correct a proof enc⟩

end Regpat.Machine
