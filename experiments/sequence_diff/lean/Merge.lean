-- Compression of prefixes in a layered three-way merge graph.
namespace Merge

-- The candidate vertices are pairs (base line, side line) reported
-- as possible keeps. "before" is strict increase in both coordinates.
section Ranks
variable {α : Type} {before : α → α → Prop} {n : Nat}

-- Compute the rank of v by considering only chains ending at v.
def Rank (before : α → α → Prop) (v : α) (k : Nat) :=
  (∃ p : List α, (p ++ [v]).Pairwise before ∧ p.length + 1 = k) ∧
  ∀ p : List α, (p ++ [v]).Pairwise before → p.length + 1 ≤ k

-- A longer prefix would splice onto the original suffix to beat n.
theorem ranked (trans : ∀ a b c, before a b → before b c → before a c)
    (bound : ∀ l : List α, l.Pairwise before → l.length ≤ n)
    (p s : List α) (v : α) (h : (p ++ v :: s).Pairwise before)
    (len : (p ++ v :: s).length = n) : Rank before v (p.length + 1) := by
  obtain ⟨hp,hs,cross⟩ := List.pairwise_append.mp h
  constructor
  · refine ⟨p, List.pairwise_append.mpr ⟨hp, ?_, ?_⟩, rfl⟩
    · simp
    · intro a ha b hb
      obtain rfl := List.mem_singleton.mp hb
      exact cross a ha b (by simp)
  · intro q hq
    obtain ⟨hq',_,toV⟩ := List.pairwise_append.mp hq
    have joined : (q ++ v :: s).Pairwise before := by
      refine List.pairwise_append.mpr ⟨hq',hs,?_⟩
      intro a ha b hb
      have av := toV a ha v (by simp)
      rcases List.mem_cons.mp hb with rfl | hb
      · exact av
      · exact trans _ _ _ av ((List.pairwise_cons.mp hs).1 b hb)
    have := bound _ joined
    simp only [List.length_append, List.length_cons] at this len
    omega

#print axioms ranked
end Ranks

abbrev Bytes := List UInt8
-- none represents every conflicting prefix. A conflict is irreversible.
abbrev Outcome := Option Bytes
abbrev Outcomes := Outcome → Prop

def Clean (s : Outcomes) := ∃ x, s (some x)
def Two (s : Outcomes) := ∃ x y, s (some x) ∧ s (some y) ∧ x ≠ y

-- If the summary drops any clean prefix it must retain two distinct
-- clean prefixes. Members include their concrete path witnesses in Ada.
structure Represents (small full : Outcomes) : Prop where
  sound : ∀ o, small o → full o
  bad : full none → small none
  cover : ∀ x, full (some x) → small (some x) ∨ Two small

variable {a b c d : Outcomes}

theorem Represents.clean (h : Represents a b) : Clean a ↔ Clean b := by
  constructor
  · rintro ⟨x,hx⟩; exact ⟨x,h.sound _ hx⟩
  · rintro ⟨x,hx⟩
    rcases h.cover x hx with ha | ⟨y,_,hy,_⟩
    · exact ⟨x,ha⟩
    · exact ⟨y,hy⟩

theorem Two.mono (h : Two a) (f : ∀ o, a o → b o) : Two b := by
  obtain ⟨x,y,hx,hy,n⟩ := h
  exact ⟨x,y,f _ hx,f _ hy,n⟩

theorem Represents.two (h : Represents a b) : Two a ↔ Two b := by
  constructor
  · exact fun t => t.mono h.sound
  · rintro ⟨x,y,hx,hy,n⟩
    rcases h.cover x hx with x' | t
    · rcases h.cover y hy with y' | t
      · exact ⟨x,y,x',y',n⟩
      · exact t
    · exact t

theorem Represents.trans (h : Represents a b) (k : Represents b c) : Represents a c where
  sound o p := k.sound o (h.sound o p)
  bad p := h.bad (k.bad p)
  cover x p := (k.cover x p).elim (h.cover x) (fun t => .inr (h.two.mpr t))

-- Coalesce incoming edges. Another reduction to two clean witnesses
-- and a conflict can be applied by transitivity after every union.
def union (a b : Outcomes) : Outcomes := fun o => a o ∨ b o

theorem Represents.union (h : Represents a b) (k : Represents c d) :
    Represents (Merge.union a c) (Merge.union b d) where
  sound o p := Or.imp (h.sound o) (k.sound o) p
  bad p := Or.imp h.bad k.bad p
  cover x p := by
    rcases p with u | v
    · exact Or.imp Or.inl (fun t => t.mono (fun _ => Or.inl)) (h.cover x u)
    · exact Or.imp Or.inr (fun t => t.mono (fun _ => Or.inr)) (k.cover x v)

-- Each outgoing edge appends the same bytes to every clean prefix,
-- or forces a conflict for all of them.
def step (s : Outcomes) (edge : Outcome) : Outcomes
  | none => s none ∨ (edge = none ∧ Clean s)
  | some z => ∃ x y, s (some x) ∧ edge = some y ∧ x ++ y = z

theorem Represents.step (h : Represents a b) (e : Outcome) :
    Represents (Merge.step a e) (Merge.step b e) where
  sound o p := by
    cases o with
    | none => exact Or.imp (h.sound none) (And.imp_right h.clean.mp) p
    | some z =>
      obtain ⟨x,y,hx,he,hz⟩ := p
      exact ⟨x,y,h.sound _ hx,he,hz⟩
  bad p := Or.imp h.bad (And.imp_right h.clean.mpr) p
  cover z p := by
    obtain ⟨x,y,hx,he,hz⟩ := p
    rcases h.cover x hx with u | ⟨r,s,hr,hs,n⟩
    · exact .inl ⟨x,y,u,he,hz⟩
    · exact .inr ⟨r ++ y,s ++ y,⟨r,y,hr,he,rfl⟩,⟨s,y,hs,he,rfl⟩,
                   fun eq => n (List.append_cancel_right eq)⟩

theorem classification (h : Represents a b) :
    (Clean a ↔ Clean b) ∧ (Two a ↔ Two b) ∧ (a none ↔ b none) :=
  ⟨h.clean,h.two,h.sound _,h.bad⟩

#print axioms Represents.step
#print axioms Represents.union
#print axioms Represents.trans
#print axioms classification
end Merge
