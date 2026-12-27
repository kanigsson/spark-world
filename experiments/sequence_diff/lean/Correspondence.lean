-- Coordinates count consumed elements. eq i j compares one-based offsets.
namespace Correspondence
abbrev Grid := Nat → Nat → Nat
abbrev EqualAt := Nat → Nat → Bool

inductive Path (eq : EqualAt) (x y : Nat) : Nat → Nat → Nat → Prop
  | nil : Path eq x y x y 0
  | del : Path eq x y i j c → Path eq x y (i+1) j (c+1)
  | ins : Path eq x y i j c → Path eq x y i (j+1) (c+1)
  | keep : Path eq x y i j c → eq (i+1) (j+1) = true →
      Path eq x y (i+1) (j+1) c

variable {eq : EqualAt} {x y i j m n c d : Nat} {p s : Grid}

theorem Path.append (a : Path eq x y i j c) (b : Path eq i j m n d) :
    Path eq x y m n (c+d) := by
  induction b with
  | nil => exact a
  | del _ ih => exact ih.del
  | ins _ ih => exact ih.ins
  | keep _ h ih => exact ih.keep h

-- Insert_Delete permits a mismatch diagonal of cost two. Expanding it
-- as delete then insert gives a path with precisely the same cost.
def cell (a b diag : Nat) (same : Bool) :=
  min (1 + min a b) ((if same then 0 else 2) + diag)

theorem choices (a b diag : Nat) (same : Bool) :
    cell a b diag same = a+1 ∨ cell a b diag same = b+1 ∨
    (same = true ∧ cell a b diag same = diag) ∨ cell a b diag same = diag+2 := by
  unfold cell; cases same <;> simp <;> omega

structure Prefix (eq : EqualAt) (p : Grid) : Prop where
  zeroX : ∀ j, p 0 j = j
  zeroY : ∀ i, p i 0 = i
  step : ∀ i j, p (i+1) (j+1) =
    cell (p i (j+1)) (p (i+1) j) (p i j) (eq (i+1) (j+1))

structure Suffix (eq : EqualAt) (s : Grid) (m n : Nat) : Prop where
  endX : ∀ j, j ≤ n → s m j = n-j
  endY : ∀ i, i ≤ m → s i n = m-i
  step : ∀ i j, i < m → j < n → s i j =
    cell (s (i+1) j) (s i (j+1)) (s (i+1) (j+1)) (eq (i+1) (j+1))

theorem Prefix.lower (h : Prefix eq p) (a : Path eq 0 0 i j c) : p i j ≤ c := by
  induction a with
  | nil => rw [h.zeroX]; exact Nat.le_refl _
  | @del i j c _ ih =>
    cases j with
    | zero => simp only [h.zeroY] at *; omega
    | succ j => rw [h.step]; unfold cell; omega
  | @ins i j c _ ih =>
    cases i with
    | zero => simp only [h.zeroX] at *; omega
    | succ i => rw [h.step]; unfold cell; omega
  | keep _ q ih => rw [h.step]; unfold cell; rw [q]; simp only [↓reduceIte]; omega

theorem Prefix.attain (h : Prefix eq p) (i j : Nat) :
    Path eq 0 0 i j (p i j) := by
  match i, j with
  | 0, 0 => rw [h.zeroX]; exact .nil
  | i+1, 0 =>
    have a := (attain h i 0).del
    rw [h.zeroY] at a ⊢; exact a
  | 0, j+1 =>
    have a := (attain h 0 j).ins
    rw [h.zeroX] at a ⊢; exact a
  | i+1, j+1 =>
    rw [h.step]
    rcases choices (p i (j+1)) (p (i+1) j) (p i j) (eq (i+1) (j+1))
      with e | e | ⟨q,e⟩ | e <;> rw [e]
    · exact (attain h i (j+1)).del
    · exact (attain h (i+1) j).ins
    · exact (attain h i j).keep q
    · exact (attain h i j).del.ins
termination_by i+j

theorem Suffix.lower (h : Suffix eq s m n) (a : Path eq x y i j c)
    (hi : i ≤ m) (hj : j ≤ n) : s x y ≤ c + s i j := by
  induction a with
  | nil => omega
  | @del i j c _ ih =>
    specialize ih (by omega) hj
    by_cases e : j = n
    · subst j; rw [h.endY _ (by omega)] at ih ⊢; omega
    · rw [h.step i j (by omega) (by omega)] at ih; unfold cell at ih; omega
  | @ins i j c _ ih =>
    specialize ih hi (by omega)
    by_cases e : i = m
    · subst i; rw [h.endX _ (by omega)] at ih ⊢; omega
    · rw [h.step i j (by omega) (by omega)] at ih; unfold cell at ih; omega
  | @keep i j c _ q ih =>
    specialize ih (by omega) (by omega)
    rw [h.step i j (by omega) (by omega)] at ih
    unfold cell at ih; simp only [q, ↓reduceIte] at ih; omega

theorem Suffix.attain (h : Suffix eq s m n) (i j : Nat) (hi : i ≤ m) (hj : j ≤ n) :
    Path eq i j m n (s i j) := by
  by_cases ei : i = m
  · subst i; rw [h.endX _ hj]
    by_cases ej : j = n
    · subst j; rw [Nat.sub_self]; exact .nil
    · have b := (Path.ins (Path.nil (eq := eq) (x := m) (y := j))).append
        (attain h m (j+1) hi (by omega))
      rw [h.endX _ (by omega)] at b
      rwa [show 0+1+(n-(j+1)) = n-j by omega] at b
  by_cases ej : j = n
  · subst j; rw [h.endY _ hi]
    have b := (Path.del (Path.nil (eq := eq) (x := i) (y := n))).append
      (attain h (i+1) n (by omega) hj)
    rw [h.endY _ (by omega)] at b
    rwa [show 0+1+(m-(i+1)) = m-i by omega] at b
  rw [h.step _ _ (by omega) (by omega)]
  rcases choices (s (i+1) j) (s i (j+1)) (s (i+1) (j+1)) (eq (i+1) (j+1))
    with e | e | ⟨q,e⟩ | e <;> rw [e]
  · rw [Nat.add_comm]
    exact Path.append (.del .nil) (attain h (i+1) j (by omega) hj)
  · rw [Nat.add_comm]
    exact Path.append (.ins .nil) (attain h i (j+1) hi (by omega))
  · simpa using Path.append (.keep .nil q) (attain h (i+1) (j+1) (by omega) (by omega))
  · rw [Nat.add_comm]
    exact Path.append (.ins (.del .nil)) (attain h (i+1) (j+1) (by omega) (by omega))
termination_by m-i+(n-j)

-- A path through a specified edit consists of two paths and that edit.
def Eligible (eq : EqualAt) (n x j : Nat) (keep : Bool) :=
  j ≤ n ∧ (keep = true → 0 < j ∧ eq x j = true)

def Through (p s : Grid) (x j : Nat) (keep : Bool) :=
  p (x-1) (if keep then j-1 else j) + (if keep then 0 else 1) + s x j

def Via (eq : EqualAt) (m n x j : Nat) (keep : Bool) (cost : Nat) :=
  Eligible eq n x j keep ∧ ∃ l r,
    Path eq 0 0 (x-1) (if keep then j-1 else j) l ∧
    Path eq x j m n r ∧ cost = l + (if keep then 0 else 1) + r

variable {k : Bool}

-- A path must pay for the imbalance in lengths at least once.
theorem Path.imbalance (h : Path eq x y i j c) :
    i + y ≤ j + x + c ∧ j + x ≤ i + y + c := by
  induction h <;> omega

-- The band uses consumed coordinates after the crossing. Split the
-- total cost into deletions and insertions as in Shortest_Scripts.Probe.
theorem Via.in_band {del ins : Nat} (h : Via eq m n x j k c)
    (hx : 0 < x) (total : del + ins = c) (balance : m + ins = n + del) :
    x ≤ j + del ∧ j ≤ x + ins := by
  obtain ⟨⟨_,e⟩,l,r,a,b,w⟩ := h
  have u := a.imbalance
  have v := b.imbalance
  cases k
  · simp only [Bool.false_eq_true, ↓reduceIte] at u w
    omega
  · have hj := (e rfl).1
    simp only [↓reduceIte] at u w
    omega

theorem Via.path (h : Via eq m n x j k c) (hx : 0 < x) : Path eq 0 0 m n c := by
  obtain ⟨⟨_,e⟩,l,r,a,b,rfl⟩ := h
  cases k
  · have u := a.del
    rw [Nat.sub_add_cancel hx] at u
    exact u.append b
  · obtain ⟨hj,q⟩ := e rfl
    simp only [↓reduceIte] at a ⊢
    have u := a.keep (by simp [Nat.sub_add_cancel hx, Nat.sub_add_cancel hj,q])
    rw [Nat.sub_add_cancel hx, Nat.sub_add_cancel hj] at u
    exact u.append b

theorem Path.cross (a : Path eq 0 0 m n c) (hx : 0 < x) (hm : x ≤ m) :
    ∃ j k, Via eq m n x j k c := by
  induction a with
  | nil => omega
  | @del i j c a ih =>
    by_cases e : x = i+1
    · subst x
      exact ⟨j,false,⟨by omega,by simp⟩,c,0,a,.nil,rfl⟩
    obtain ⟨t,k,h,l,r,u,v,w⟩ := ih (by omega)
    exact ⟨t,k,h,l,r+1,u,v.del,by omega⟩
  | @ins i j c a ih =>
    obtain ⟨t,k,⟨b,h⟩,l,r,u,v,w⟩ := ih hm
    exact ⟨t,k,⟨by omega,h⟩,l,r+1,u,v.ins,by omega⟩
  | @keep i j c a q ih =>
    by_cases e : x = i+1
    · subst x
      exact ⟨j+1,true,⟨by omega,fun _ => ⟨by omega,q⟩⟩,c,0,a,.nil,rfl⟩
    obtain ⟨t,k,⟨b,h⟩,l,r,u,v,w⟩ := ih (by omega)
    exact ⟨t,k,⟨by omega,h⟩,l,r,u,v.keep q,w⟩

theorem Via.lower (h : Via eq m n x j k c) (hp : Prefix eq p) (hs : Suffix eq s m n) :
    Through p s x j k ≤ c := by
  obtain ⟨_,l,r,a,b,w⟩ := h
  have u := hp.lower a
  have v := hs.lower b (by omega) (by omega)
  rw [hs.endX n (by omega)] at v
  unfold Through; omega

theorem realize (hp : Prefix eq p) (hs : Suffix eq s m n)
    (hm : x ≤ m) (h : Eligible eq n x j k) :
    Via eq m n x j k (Through p s x j k) :=
  ⟨h,_,_,hp.attain _ _,hs.attain _ _ hm h.1,rfl⟩

-- The minimum conditions in Analyze's postcondition.
structure Minimum (eq : EqualAt) (p s : Grid) (n x d : Nat) : Prop where
  lower : ∀ j k, Eligible eq n x j k → d ≤ Through p s x j k
  attained : ∃ j k, Eligible eq n x j k ∧ d = Through p s x j k

theorem distance (hp : Prefix eq p) (hs : Suffix eq s m n)
    (hx : 0 < x) (hm : x ≤ m) (best : Minimum eq p s n x d) : d = p m n := by
  obtain ⟨j,k,h⟩ := (hp.attain m n).cross hx hm
  have a := Nat.le_trans (best.lower j k h.1) (h.lower hp hs)
  obtain ⟨t,b,e,w⟩ := best.attained
  have z := hp.lower ((realize hp hs hm e).path hx)
  omega

-- Analyze_All computes the full prefix optimum once. Testing each
-- crossing against that distance avoids a separate minimum per row.
theorem global_crossing (hp : Prefix eq p) (hs : Suffix eq s m n)
    (hx : 0 < x) (hm : x ≤ m) (j : Nat) (k : Bool) :
    (Eligible eq n x j k ∧ p m n = Through p s x j k) ↔ Via eq m n x j k (p m n) := by
  constructor
  · rintro ⟨e,w⟩
    rw [w]; exact realize hp hs hm e
  · intro h
    exact ⟨h.1,Nat.le_antisymm (hp.lower ((realize hp hs hm h.1).path hx)) (h.lower hp hs)⟩

theorem row_nonempty (hp : Prefix eq p) (hs : Suffix eq s m n)
    (hx : 0 < x) (hm : x ≤ m) :
    ∃ j k, Eligible eq n x j k ∧ p m n = Through p s x j k := by
  obtain ⟨j,k,h⟩ := (hp.attain m n).cross hx hm
  exact ⟨j,k,(global_crossing hp hs hx hm j k).mpr h⟩

-- Both directions, independently for every reported keep and deletion gap.
theorem exact_crossing (hp : Prefix eq p) (hs : Suffix eq s m n)
    (hx : 0 < x) (hm : x ≤ m) (best : Minimum eq p s n x d) (j : Nat) (k : Bool) :
    (Eligible eq n x j k ∧ d = Through p s x j k) ↔ Via eq m n x j k (p m n) := by
  rw [distance hp hs hx hm best]
  exact global_crossing hp hs hx hm j k

-- Executable instances for replay. The suffix grid counts down from the
-- far corner, with the same cell rule and reversed equality lookup.
def optimum (eq : EqualAt) : Grid
  | 0, j => j
  | i+1, 0 => i+1
  | i+1, j+1 => cell (optimum eq i (j+1)) (optimum eq (i+1) j)
      (optimum eq i j) (eq (i+1) (j+1))

theorem prefix_grid (eq : EqualAt) : Prefix eq (optimum eq) where
  zeroX j := by simp [optimum]
  zeroY i := by cases i <;> simp [optimum]
  step i j := by rw [optimum]

def remaining (eq : EqualAt) (m n : Nat) : Grid := fun i j =>
  optimum (fun u v => eq (m+1-u) (n+1-v)) (m-i) (n-j)

theorem suffix_grid (eq : EqualAt) (m n : Nat) : Suffix eq (remaining eq m n) m n where
  endX j _ := by simp [remaining, (prefix_grid _).zeroX]
  endY i _ := by simp [remaining, (prefix_grid _).zeroY]
  step i j hi hj := by
    unfold remaining
    rw [show m-i = m-(i+1)+1 by omega, show n-j = n-(j+1)+1 by omega,
        (prefix_grid _).step, show m+1-(m-(i+1)+1) = i+1 by omega,
        show n+1-(n-(j+1)+1) = j+1 by omega]

#print axioms Via.in_band
#print axioms global_crossing
#print axioms row_nonempty
#print axioms distance
#print axioms exact_crossing
end Correspondence
