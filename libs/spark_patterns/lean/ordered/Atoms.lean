import Stride

/-! Match the atom interface with a saved width, a Boolean test at an
offset, and a maximal-prefix count. The proof uses only the count
contract. The concrete counting loop may test several bytes at once. -/

namespace Regpat

variable {C R : Type}

/-- The saved capture environment determines a backreference's width. -/
def primitive (width : C → Nat) (accept : Cursor C → Bool) : Atom C :=
  fun t => if accept t then some (width t.captures) else none

theorem primitive_fixed (width : C → Nat) (accept : Cursor C → Bool) (registers : C) :
    Fixed (primitive width accept) registers (width registers) := by
  intro t d same hit
  cases h : accept t <;> simp [primitive, h, same] at hit
  exact hit.symm

/-- A zero-width assertion is attempted at most once. Its success is
required exactly when the multiplier has a positive lower bound. -/
theorem assertion_first (p : Preference) (width : C → Nat)
    (accept : Cursor C → Bool) (s : Cursor C) (zero : width s.captures = 0)
    (lo hi : Nat) (valid : lo ≤ hi) (k : Cursor C → Tree R) :
    (if lo = 0 ∨ accept s then (k s).dfs else none) =
      (stepwise p (primitive width accept) lo hi s k).results.head? := by
  rw [← stride_first p (primitive_fixed width accept s.captures)]
  simp [stride, zero, valid, primitive]

def GreedyCount (accept : Cursor C → Bool) (s : Cursor C) (w limit n : Nat) : Prop :=
  n ≤ limit ∧ (∀ j, j < n → accept (s.move (j * w)) = true) ∧
    (n = limit ∨ accept (s.move (n * w)) = false)

private theorem maximal_le {accept : Cursor C → Bool} {s : Cursor C} {w limit x y : Nat}
    (left : GreedyCount accept s w limit x) (right : GreedyCount accept s w limit y) :
    x ≤ y := by
  rcases right.2.2 with rfl | failed
  · exact left.1
  · by_cases lt : y < x
    · rw [left.2.1 y lt] at failed
      contradiction
    · omega

theorem greedy_count_exact (width : C → Nat) (accept : Cursor C → Bool)
    (s : Cursor C) (limit n : Nat) :
    GreedyCount accept s (width s.captures) limit n ↔
      n = count (primitive width accept) limit s := by
  let a := primitive width accept
  have fixed := primitive_fixed width accept s.captures
  have atIndex (j : Nat) (hj : j ≤ count a limit s) :
      endpoint a j s = s.move (j * width s.captures) :=
    fixed_endpoint fixed ((count_exact a limit j s).mp hj).2
  have spec : GreedyCount accept s (width s.captures) limit (count a limit s) := by
    refine ⟨count_bound a limit s, ?_, ?_⟩
    · intro j hj
      have le := Nat.le_of_lt hj
      have split := count_split le
      rw [atIndex j le] at split
      cases h : accept (s.move (j * width s.captures)) with
      | true => rfl
      | false =>
        have miss : a (s.move (j * width s.captures)) = none := by simp [a, primitive, h]
        rw [miss_count miss] at split
        omega
    · rcases count_stops a limit s with done | failed
      · exact Or.inl done
      · rw [atIndex _ (Nat.le_refl _)] at failed
        exact Or.inr (by simpa [a, primitive] using failed)
  exact ⟨fun h => Nat.le_antisymm (maximal_le h spec) (maximal_le spec h),
         fun h => h.symm ▸ spec⟩

/-- Count once, then try candidate offsets by arithmetic from the saved
origin. For an unbounded atom the limit is the remaining input length. -/
theorem greedy_count_first (p : Preference) (width : C → Nat)
    (accept : Cursor C → Bool) (s : Cursor C) (positive : 0 < width s.captures)
    (lo limit n : Nat) (maximal : GreedyCount accept s (width s.captures) limit n)
    (k : Cursor C → Tree R) :
    probe p lo n (fun i => (k (s.move (i * width s.captures))).dfs) =
      (stepwise p (primitive width accept) lo limit s k).results.head? := by
  rw [← stride_first p (primitive_fixed width accept s.captures),
      (greedy_count_exact width accept s limit n).mp maximal]
  simp [stride, Nat.ne_of_gt positive]

/-- Visit the inclusive bounds emitted by Choices with a positive step.
A reversed interval (N < Low) represents the empty progression. -/
def progression (p : Preference) (base lo n d : Nat) : List Nat :=
  if n < lo then [] else
    let first := base + lo * d
    let last := base + n * d
    let forward := List.range' first ((last - first) / d + 1) d
    match p with
    | .lazy => forward
    | .greedy => forward.reverse

private theorem map_endpoints (base lo size d : Nat) :
    (List.range' lo size).map (fun i => base + i * d) =
      List.range' (base + lo * d) size d := by
  induction size generalizing lo with
  | zero => simp
  | succ size ih => simp only [List.range'_succ, List.map_cons, ih, Nat.succ_mul, Nat.add_assoc]

theorem progression_eq (p : Preference) (base lo n d : Nat) (positive : 0 < d) :
    progression p base lo n d = (indices p lo n).map (fun i => base + i * d) := by
  by_cases h : n < lo
  · have no : n + 1 - lo = 0 := by omega
    cases p <;> simp [progression, h, indices, no]
  · have size : n + 1 - lo = n - lo + 1 := by omega
    cases p <;>
      simp only [progression, ite_eq_right h, Nat.add_sub_add_left, ← Nat.sub_mul,
                 Nat.mul_div_cancel _ positive, indices, size, List.map_reverse, map_endpoints]

/-- Try_Endpoint with a goal already known to be inside the window.
The two truncated differences sum to the absolute distance. -/
def tryEndpoints (d : Nat) (positive : 0 < d) (pos goal : Nat) : List Nat :=
  if pos - goal + (goal - pos) < d then [pos]
  else if pos < goal then pos :: tryEndpoints d positive (pos + d) goal
  else pos :: tryEndpoints d positive (pos - d) goal
termination_by pos - goal + (goal - pos)
decreasing_by all_goals omega

private theorem endpoint_ranges (d : Nat) (positive : 0 < d) (first n : Nat) :
    tryEndpoints d positive first (first + n * d) = List.range' first (n + 1) d ∧
    tryEndpoints d positive (first + n * d) first = (List.range' first (n + 1) d).reverse := by
  induction n generalizing first with
  | zero =>
    simp only [Nat.zero_mul, Nat.add_zero]
    rw [tryEndpoints]
    simp [positive]
  | succ n ih =>
    constructor
    · rw [Nat.succ_mul, tryEndpoints, ite_eq_right (by omega), ite_eq_left (by omega),
          List.range'_succ, show first + (n * d + d) = first + d + n * d by omega]
      exact congrArg (first :: ·) (ih (first + d)).1
    · rw [Nat.succ_mul, tryEndpoints, ite_eq_right (by omega), ite_eq_right (by omega),
          show first + (n * d + d) - d = first + n * d by omega, (ih first).2,
          List.range'_concat (n := n + 1)]
      simp [Nat.mul_succ, Nat.mul_comm d n]

/-- Starting at either bound and moving one step toward the opposite
bound visits the entire progression exactly in the selected order. -/
theorem try_endpoints_eq (p : Preference) (base lo n d : Nat)
    (positive : 0 < d) (nonempty : lo ≤ n) :
    let first := base + lo * d
    let last := base + n * d
    (match p with
     | .lazy => tryEndpoints d positive first last
     | .greedy => tryEndpoints d positive last first) = progression p base lo n d := by
  have endpoints := endpoint_ranges d positive (base + lo * d) (n - lo)
  rw [Nat.add_assoc, ← Nat.add_mul, Nat.add_sub_of_le nonempty] at endpoints
  cases p <;>
    simp only [progression, ite_eq_right (Nat.not_lt_of_ge nonempty),
               Nat.add_sub_add_left, ← Nat.sub_mul, Nat.mul_div_cancel _ positive,
               endpoints.1, endpoints.2]

def choices (p : Preference) (base lo n d : Nat) (passes : Bool) : List Nat :=
  if d = 0 then
    if lo = 0 ∨ passes then [base] else []
  else progression p base lo n d

/-- Connect the two branches of Choices to the ordered expansion. For
positive width use the counting limit. For zero width use the declared
upper bound or any finite upper bound at least Low for an unbounded atom. -/
theorem choices_first (p : Preference) (width : C → Nat)
    (accept : Cursor C → Bool) (s : Cursor C) (lo hi n : Nat)
    (valid : width s.captures = 0 → lo ≤ hi)
    (maximal : 0 < width s.captures → GreedyCount accept s (width s.captures) hi n)
    (k : Cursor C → Tree R) :
    (choices p s.pos lo n (width s.captures) (accept s)).findSome?
      (fun pos => (k ⟨pos, s.captures⟩).dfs) =
      (stepwise p (primitive width accept) lo hi s k).results.head? := by
  by_cases zero : width s.captures = 0
  · rw [← assertion_first p width accept s zero lo hi (valid zero)]
    simp only [choices, ite_eq_left zero]
    split <;> simp
  · have pos := Nat.pos_of_ne_zero zero
    rw [← greedy_count_first p width accept s pos lo hi n (maximal pos)]
    simp only [choices, ite_eq_right zero, progression_eq p _ _ _ _ pos,
               List.findSome?_map, probe, Function.comp_def, Cursor.move]

end Regpat
