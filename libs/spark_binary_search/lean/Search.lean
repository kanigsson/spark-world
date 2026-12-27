import Std

/- Discrete indices are their integer positions. The mathematical upper
   endpoint h is exclusive. When reserve is true, the Ada upper endpoint
   is h - 1 and the final test of that position is still pending. -/
namespace BinarySearch

abbrev Predicate := Int → Bool

def Ordered (p : Predicate) (l h : Int) : Prop :=
  ∀ i j, l ≤ i → i ≤ j → j < h → p j = true → p i = true

structure Result where
  cut : Int
  trace : List Int

def Result.probe (r : Result) (i : Int) : Result := ⟨r.cut, i :: r.trace⟩

structure Good (p : Predicate) (l h : Int) (n : Nat) (r : Result) : Prop where
  lower : l ≤ r.cut
  upper : r.cut ≤ h
  partition : ∀ i, l ≤ i → i < h → (p i = true ↔ i < r.cut)
  probes : ∀ i ∈ r.trace, l ≤ i ∧ i < h
  distinct : r.trace.Nodup
  cost : r.trace.length ≤ n

variable {p : Predicate} {l h m : Int} {n : Nat} {r : Result}

private theorem right (ordered : Ordered p l h) (a : l ≤ m) (b : m < h)
    (hit : p m = true) (ok : Good p (m+1) h n r) :
    Good p l h (n+1) (r.probe m) := by
  rcases ok with ⟨lo,hi,part,inside,nodup,cost⟩
  unfold Result.probe
  refine ⟨by dsimp; omega, hi, ?_, ?_, List.nodup_cons.mpr ⟨?_,nodup⟩, by simpa⟩
  · intro i il ih
    by_cases e : i ≤ m
    · exact iff_of_true (ordered i m il e b hit) (by dsimp; omega)
    · exact part i (by omega) ih
  · intro i mem
    rcases List.mem_cons.mp mem with eq | rest
    · exact eq.symm ▸ ⟨a,b⟩
    · have := inside i rest
      omega
  · intro mem
    have := inside m mem
    omega

private theorem left (ordered : Ordered p l h) (a : l ≤ m) (b : m < h)
    (miss : p m ≠ true) (ok : Good p l m n r) :
    Good p l h (n+1) (r.probe m) := by
  rcases ok with ⟨lo,hi,part,inside,nodup,cost⟩
  unfold Result.probe
  refine ⟨lo, by dsimp; omega, ?_, ?_, List.nodup_cons.mpr ⟨?_,nodup⟩, by simpa⟩
  · intro i il ih
    by_cases e : i < m
    · exact part i il e
    · exact iff_of_false (fun hit => miss (ordered m i a (by omega) ih hit)) (by dsimp; omega)
  · intro i mem
    rcases List.mem_cons.mp mem with eq | rest
    · exact eq.symm ▸ ⟨a,b⟩
    · have := inside i rest
      omega
  · intro mem
    have := inside m mem
    omega

def mid (l h : Int) (reserve : Bool) : Int :=
  (l + h - (if reserve then 1 else 0)) / 2

theorem halves (a : l < h) (reserve : Bool) :
    l ≤ mid l h reserve ∧ mid l h reserve < h ∧
    2 * (mid l h reserve - l) ≤ h - l ∧
    2 * (h - (mid l h reserve + 1)) ≤ h - l := by
  cases reserve <;> simp [mid] <;> omega

-- After the first probe, the live interval is at most halved per probe.
def scan (p : Predicate) (l h : Int) (reserve : Bool) : Result :=
  if e : l < h then
    let m := mid l h reserve
    if p m then (scan p (m+1) h reserve).probe m
    else (scan p l m false).probe m
  else ⟨l, []⟩
termination_by (h - l).toNat
decreasing_by all_goals have := halves e reserve; omega

private theorem scan_ok (ordered : Ordered p l h) (bounds : l ≤ h)
    (width : h - l < (2 : Int)^n) (reserve : Bool) :
    Good p l h n (scan p l h reserve) := by
  induction n generalizing l h reserve with
  | zero =>
    rw [scan, dite_eq_right (by simp at width; omega)]
    exact ⟨(Int.le_refl _), bounds, by simp at width; intros; omega, by simp, by simp, by simp⟩
  | succ d ih =>
    rw [scan]
    split
    · rename_i lt
      have := halves lt reserve
      rw [Int.pow_succ] at width
      dsimp only
      split
      · rename_i hit
        apply right ordered this.1 this.2.1 hit
        apply ih _ (by omega) (by omega)
        exact fun i j a => ordered i j (by omega)
      · rename_i miss
        apply left ordered this.1 this.2.1 miss
        apply ih _ (by omega) (by omega)
        exact fun i j a b c => ordered i j a b (by omega)
    · exact ⟨(Int.le_refl _), bounds, by intros; omega, by simp, by simp, by simp⟩

-- Start is arbitrary. A negative answer rules out the reserved endpoint.
def search (p : Predicate) (l h start : Int) (reserve : Bool) : Result :=
  if p start then (scan p (start+1) h reserve).probe start
  else (scan p l start false).probe start

theorem correct (ordered : Ordered p l h) (a : l ≤ m) (b : m < h)
    (width : h - l ≤ (2 : Int)^n) (reserve : Bool) :
    Good p l h (n+1) (search p l h m reserve) ∧
      (search p l h m reserve).trace.head? = some m := by
  unfold search
  split
  · rename_i hit
    refine ⟨right ordered a b hit (scan_ok ?_ (by omega) (by omega) _), rfl⟩
    exact fun i j il => ordered i j (by omega)
  · rename_i miss
    refine ⟨left ordered a b miss (scan_ok ?_ a (by omega) _), rfl⟩
    exact fun i j il ij jh => ordered i j il ij (by omega)

-- The API returns cut or cut - 1. The two endpoint preconditions suffice
-- even if the Ada subtype and its base type have different bounds.
theorem representable (ok : Good p l h n r) (nonempty : l < h)
    (lo hi : Int) (a : lo ≤ l) (b : h - 1 ≤ hi) (lower : Bool)
    (fits : if lower then h - 1 < hi ∨ p (h-1) ≠ true else lo < l ∨ p l = true) :
    lo ≤ (if lower then r.cut else r.cut-1) ∧ (if lower then r.cut else r.cut-1) ≤ hi := by
  have front := ok.partition l (Int.le_refl _) nonempty
  have back := ok.partition (h-1) (by omega) (by omega)
  have bottom := ok.lower
  have top := ok.upper
  cases lower
  · change lo ≤ r.cut - 1 ∧ r.cut - 1 ≤ hi
    change lo < l ∨ p l = true at fits
    rw [front] at fits
    omega
  · change lo ≤ r.cut ∧ r.cut ≤ hi
    change h - 1 < hi ∨ p (h-1) ≠ true at fits
    unfold Ne at fits
    rw [back] at fits
    omega

theorem midpoint (a b : Int) (increasing : a < b) :
    a + (b - a).tdiv 2 = (a + b) / 2 ∧
    (a + b).tdiv 2 + min 0 ((a + b).tmod 2) = (a + b) / 2 := by
  rw [Int.tdiv_eq_ediv_of_nonneg (show 0 ≤ b - a by omega)]
  rw [Int.tmod_def, Int.tdiv_eq_ediv, show Int.sign 2 = 1 by decide]
  split <;> omega

end BinarySearch

-- Any extra axiom on a main theorem changes the checked output.
/-- info: 'BinarySearch.correct' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in
#print axioms BinarySearch.correct

/-- info: 'BinarySearch.representable' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in
#print axioms BinarySearch.representable

/-- info: 'BinarySearch.midpoint' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in
#print axioms BinarySearch.midpoint
