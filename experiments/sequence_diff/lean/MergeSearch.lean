import Merge

/- A layered graph is given in reverse order. Each vertex lists its
   incoming edges, each carrying a source vertex and a merge fragment.
   A witness lists the actual edges, most recent first. -/
namespace Merge.Search
structure Edge where
  source : Nat
  emit : Outcome
  deriving DecidableEq

abbrev Layer := Nat → List Edge
abbrev Route := List Edge
abbrev Frontier := Nat → List Route

def result : Route → Outcome
  | [] => some []
  | e :: p => (result p).bind fun b => e.emit.map (b ++ ·)

def values (rs : List Route) : Outcomes := fun o => ∃ p ∈ rs, result p = o

def distinct (rs : List Route) : Bool :=
  rs.any fun p => rs.any fun q =>
    (result p).isSome && (result q).isSome && result p != result q

theorem distinct_iff (rs : List Route) : distinct rs ↔ Two (values rs) := by
  simp only [distinct, List.any_eq_true, Bool.and_eq_true, bne_iff_ne]
  constructor
  · rintro ⟨p,hp,q,hq,⟨a,b⟩,ne⟩
    obtain ⟨x,hx⟩ := Option.isSome_iff_exists.mp a
    obtain ⟨y,hy⟩ := Option.isSome_iff_exists.mp b
    exact ⟨x,y,⟨p,hp,hx⟩,⟨q,hq,hy⟩,by rintro rfl; exact ne (hx.trans hy.symm)⟩
  · rintro ⟨x,y,⟨p,hp,hx⟩,⟨q,hq,hy⟩,ne⟩
    exact ⟨p,hp,q,hq,by simp [hx,hy,ne]⟩

def skip (p : Route) (rs : List Route) : Bool :=
  rs.any (fun q => result q == result p) || ((result p).isSome && distinct rs)

def reduce : List Route → List Route
  | [] => []
  | p :: ps =>
    let rest := reduce ps
    if skip p rest then rest else p :: rest

theorem subset (ps : List Route) : reduce ps ⊆ ps := by
  induction ps with
  | nil => exact List.Subset.refl _
  | cons p ps ih =>
    simp only [reduce]
    split
    · exact List.Subset.trans ih (List.subset_cons_of_subset _ (List.Subset.refl _))
    · exact List.cons_subset_cons _ ih

theorem cons_values (p : Route) (ps : List Route) :
    values (p :: ps) = union (fun o => result p = o) (values ps) := by
  funext o
  simp [values, union, or_and_right, exists_or]

theorem compression (ps : List Route) : Represents (values (reduce ps)) (values ps) := by
  induction ps with
  | nil => exact ⟨fun _ h => h,id,fun _ h => .inl h⟩
  | cons p ps ih =>
    rw [cons_values]
    simp only [reduce]
    split
    next h =>
      simp only [skip, Bool.or_eq_true, Bool.and_eq_true, List.any_eq_true,
                 beq_iff_eq, distinct_iff] at h
      refine ⟨fun _ v => .inr (ih.sound _ v), ?_, ?_⟩
      · rintro (eq|v)
        · rcases h with ⟨q,hq,e⟩ | ⟨s,_⟩
          · exact ⟨q,hq,e.trans eq⟩
          · simp [eq] at s
        · exact ih.bad v
      · rintro x (eq|v)
        · rcases h with ⟨q,hq,e⟩ | ⟨_,t⟩
          · exact .inl ⟨q,hq,e.trans eq⟩
          · exact .inr t
        · exact ih.cover _ v
    next =>
      rw [cons_values]
      exact Represents.union ⟨fun _ h => h,id,fun _ h => .inl h⟩ ih

def incoming (f : Frontier) (es : List Edge) : List Route :=
  es.flatMap fun e => (f e.source).map (e :: ·)

theorem cons_incoming (f : Frontier) (e : Edge) (es : List Edge) :
    values (incoming f (e :: es)) =
    union (step (values (f e.source)) e.emit) (values (incoming f es)) := by
  funext o
  simp only [incoming, List.flatMap_cons, values, List.mem_append, List.mem_map,
    or_and_right, exists_or, union]
  apply propext
  apply or_congr_left
  cases o with
  | none =>
    simp only [step, Clean, values]
    constructor
    · rintro ⟨_,⟨p,hp,rfl⟩,h⟩
      rw [result] at h
      cases v : result p with
      | none => exact .inl ⟨p,hp,v⟩
      | some x =>
        exact .inr ⟨by simpa [v] using h, x,p,hp,v⟩
    · rintro (⟨p,hp,v⟩|⟨he,x,p,hp,v⟩)
      · exact ⟨_,⟨p,hp,rfl⟩,by simp [result,v]⟩
      · exact ⟨_,⟨p,hp,rfl⟩,by simp [result,v,he]⟩
  | some z =>
    simp only [step, values]
    constructor
    · rintro ⟨_,⟨p,hp,rfl⟩,h⟩
      simp only [result, Option.bind_eq_some_iff, Option.map_eq_some_iff] at h
      obtain ⟨x,hx,y,hy,hz⟩ := h
      exact ⟨x,y,⟨p,hp,hx⟩,hy,hz⟩
    · rintro ⟨x,y,⟨p,hp,hx⟩,hy,rfl⟩
      exact ⟨_,⟨p,hp,rfl⟩,by simp [result,hx,hy]⟩

theorem advance (f g : Frontier) (h : ∀ i, Represents (values (f i)) (values (g i)))
    (es : List Edge) : Represents (values (incoming f es)) (values (incoming g es)) := by
  induction es with
  | nil => exact ⟨fun _ v => v,id,fun _ v => .inl v⟩
  | cons e es ih =>
    rw [cons_incoming, cons_incoming]
    exact ((h e.source).step e.emit).union ih

-- Switching off compression enumerates every path from vertex zero.
def walk (compact : Bool) : List Layer → Frontier
  | [], q => if q = 0 then [[]] else []
  | layer :: layers, q =>
    let ps := incoming (walk compact layers) (layer q)
    if compact then reduce ps else ps

theorem complete (layers : List Layer) (q : Nat) :
    Represents (values (walk true layers q)) (values (walk false layers q)) := by
  induction layers generalizing q with
  | nil => exact ⟨fun _ v => v,id,fun _ v => .inl v⟩
  | cons layer layers ih =>
    simp only [walk, ite_true, Bool.false_eq_true, ite_false]
    exact (compression _).trans (advance _ _ ih _)

theorem witness (layers : List Layer) (q : Nat) :
    walk true layers q ⊆ walk false layers q := by
  induction layers generalizing q with
  | nil => exact List.Subset.refl _
  | cons layer layers ih =>
    simp only [walk, ite_true, Bool.false_eq_true, ite_false]
    apply List.Subset.trans (subset _)
    intro p hp
    simp only [incoming, List.mem_flatMap, List.mem_map] at hp ⊢
    obtain ⟨e,he,r,hr,rfl⟩ := hp
    exact ⟨e,he,r,ih _ hr,rfl⟩

/- For explanation, edges emit the rendered fragments, including any
   conflict markers. The state distinguishes conflict status and start
   of line. At each state, keep one path per matching prefix. Since the
   target fixes all bytes up to that position, its length suffices. -/
def select (target : Bytes) : List Route → List Route
  | [] => []
  | p :: ps =>
    let rest := select target ps
    match result p with
    | none => rest
    | some x =>
      if x.isPrefixOf target && !(rest.any (fun q => result q == some x))
      then p :: rest else rest

theorem select_subset (t : Bytes) (ps : List Route) : select t ps ⊆ ps := by
  induction ps with
  | nil => exact List.Subset.refl _
  | cons p ps ih =>
    have sub : select t ps ⊆ p :: ps := List.subset_cons_of_subset _ ih
    simp only [select]
    split
    · exact sub
    · split
      · exact List.cons_subset_cons _ ih
      · exact sub

theorem select_values (t : Bytes) (ps : List Route) (x : Bytes) (hx : x <+: t) :
    values (select t ps) (some x) ↔ values ps (some x) := by
  constructor
  · rintro ⟨p,hp,h⟩
    exact ⟨p,select_subset t ps hp,h⟩
  · induction ps with
    | nil => exact id
    | cons p ps ih =>
      rw [cons_values]
      rintro (h|h)
      · simp only [select, h, List.isPrefixOf_iff_prefix.mpr hx, Bool.true_and]
        split
        · exact ⟨p,by simp,h⟩
        next hn =>
          simp at hn
          exact hn
      · obtain ⟨q,hq,e⟩ := ih h
        refine ⟨q,?_,e⟩
        simp only [select]
        split
        · exact hq
        · split
          · exact List.mem_cons_of_mem _ hq
          · exact hq

def explain (t : Bytes) : List Layer → Frontier
  | [], q => if q = 0 then [[]] else []
  | layer :: layers, q => select t (incoming (explain t layers) (layer q))

theorem explanation_witness (t : Bytes) (layers : List Layer) (q : Nat) :
    explain t layers q ⊆ walk false layers q := by
  induction layers generalizing q with
  | nil => exact List.Subset.refl _
  | cons layer layers ih =>
    simp only [explain, walk, Bool.false_eq_true, ite_false]
    apply List.Subset.trans (select_subset _ _)
    intro p hp
    simp only [incoming, List.mem_flatMap, List.mem_map] at hp ⊢
    obtain ⟨e,he,r,hr,rfl⟩ := hp
    exact ⟨e,he,r,ih _ hr,rfl⟩

theorem prefixes (t : Bytes) (layers : List Layer) (q : Nat) (x : Bytes)
    (hx : x <+: t) (h : values (walk false layers q) (some x)) :
    values (explain t layers q) (some x) := by
  induction layers generalizing q x with
  | nil => exact h
  | cons layer layers ih =>
    rw [explain, select_values t _ x hx]
    simp only [walk, Bool.false_eq_true, ite_false, values, incoming, List.mem_flatMap,
               List.mem_map] at h
    obtain ⟨_,⟨e,he,p,hp,rfl⟩,out⟩ := h
    simp only [result, Option.bind_eq_some_iff, Option.map_eq_some_iff] at out
    obtain ⟨a,ha,b,hb,rfl⟩ := out
    obtain ⟨r,hr,eq⟩ := ih e.source a ((List.prefix_append a b).trans hx) ⟨p,hp,ha⟩
    refine ⟨e :: r,?_,by simp [result,eq,hb]⟩
    exact List.mem_flatMap.mpr ⟨e,he,List.mem_map.mpr ⟨r,hr,rfl⟩⟩

theorem membership (t : Bytes) (layers : List Layer) (q : Nat) :
    values (explain t layers q) (some t) ↔ values (walk false layers q) (some t) := by
  constructor
  · rintro ⟨p,hp,h⟩
    exact ⟨p,explanation_witness t layers q hp,h⟩
  · exact prefixes t layers q t (List.prefix_refl _)

-- A path starts at zero and takes exactly one allowed edge per layer.
-- This specification is independent of the frontier representation.
def Legal : List Layer → Nat → Route → Prop
  | [], q, [] => q = 0
  | layer :: layers, q, e :: tail => e ∈ layer q ∧ Legal layers e.source tail
  | _, _, _ => False

theorem exhaustive (layers : List Layer) (q : Nat) (p : Route) :
    p ∈ walk false layers q ↔ Legal layers q p := by
  induction layers generalizing q p with
  | nil =>
    cases p <;> by_cases h : q = 0 <;> simp [walk, Legal, h]
  | cons layer layers ih =>
    cases p <;> simp [walk, incoming, Legal, ih]

def possible (layers : List Layer) (q : Nat) : Outcomes :=
  fun o => ∃ p, Legal layers q p ∧ result p = o

theorem possible_eq (layers : List Layer) (q : Nat) :
    possible layers q = values (walk false layers q) := by
  funext o
  simp only [possible, values, exhaustive]

theorem classify (layers : List Layer) (q : Nat) :
    let found := values (walk true layers q)
    let allPaths := possible layers q
    (Clean found ↔ Clean allPaths) ∧ (Two found ↔ Two allPaths) ∧
    (found none ↔ allPaths none) := by
  rw [possible_eq]
  exact classification (complete layers q)

theorem explain_iff (t : Bytes) (layers : List Layer) (q : Nat) :
    values (explain t layers q) (some t) ↔ possible layers q (some t) := by
  rw [possible_eq, membership]

#print axioms exhaustive
#print axioms classify
#print axioms explain_iff
#print axioms complete
#print axioms witness
#print axioms explanation_witness
#print axioms membership
end Merge.Search
