import Position

/-! The path language commutes with every expression constructor.
Disjointness is used only to recover the subpaths of a choice or product. -/

namespace Glushkov

variable {α : Type} {label : Label α} {X Y : Fragment}
  {p q r s : Nat} {w x y : List α}

namespace Path

theorem lift {E F : Relation} (path : Path E label p w q)
    (sub : ∀ ⦃i j⦄, E i j → F i j) : Path F label p w q := by
  induction path with
  | single a => exact .single a
  | cons a h _ ih => exact .cons a (sub h) ih

theorem join {E : Relation} (left : Path E label p x q)
    (link : E q r) (right : Path E label r y s) : Path E label p (x ++ y) s := by
  induction left with
  | single a => exact .cons a link right
  | cons a h _ ih => exact .cons a h (ih link)

/-- If all edges out of X stay in X, a path starting there uses only X. -/
theorem restrict (path : Path Y.follow label p w q) (start : X.support p)
    (stay : ∀ ⦃i j⦄, X.support i → Y.follow i j → X.follow i j) :
    Path X.follow label p w q ∧ X.support q := by
  induction path with
  | single a => exact ⟨.single a, start⟩
  | cons a h _ ih =>
    have link := stay start h
    obtain ⟨tail, final⟩ := ih (X.edge link).2
    exact ⟨.cons a link tail, final⟩

/-- A concatenation has no edges from its right factor back to its left. -/
theorem rightFactor (path : Path (X.cat Y).follow label p w q)
    (apart : X.Disjoint Y) (start : Y.support p) :
    Path Y.follow label p w q ∧ Y.support q := by
  apply restrict path start
  rintro i j hi (h | h | ⟨h, _⟩)
  · exact False.elim (apart (X.edge h).1 hi)
  · exact h
  · exact False.elim (apart (X.ends h) hi)

/-- Starting in X, either the entire path stays there or it crosses one
of the new edges from last(X) to first(Y) exactly once. -/
theorem splitCat (path : Path (X.cat Y).follow label p w q)
    (apart : X.Disjoint Y) (start : X.support p) :
    (Path X.follow label p w q ∧ X.support q) ∨
    ∃ x y l r, w = x ++ y ∧ Path X.follow label p x l ∧ X.last l ∧
      Y.first r ∧ Path Y.follow label r y q ∧ Y.support q := by
  induction path with
  | single a => exact .inl ⟨.single a, start⟩
  | @cons p q t a w letter link rest ih =>
    rcases link with h | h | ⟨hl, hr⟩
    · rcases ih (X.edge h).2 with ⟨tail, final⟩ | ⟨x, y, l, r, rfl, hx, hl, hr, hy, final⟩
      · exact .inl ⟨.cons letter h tail, final⟩
      · exact .inr ⟨a :: x, y, l, r, rfl, .cons letter h hx, hl, hr, hy, final⟩
    · exact False.elim (apart start (Y.edge h).1)
    · obtain ⟨tail, final⟩ := rest.rightFactor apart (Y.starts hr)
      exact .inr ⟨[a], w, p, q, rfl, .single letter, hl, hr, tail, final⟩

end Path

namespace Fragment

theorem accepts_zero : zero.Accepts label w ↔ False := by
  simp [Accepts, Run, zero, eps]

theorem accepts_eps : eps.Accepts label w ↔ w = [] := by
  simp [Accepts, Run, eps]

theorem accepts_leaf : (leaf p).Accepts label w ↔ ∃ a, w = [a] ∧ label p a := by
  constructor
  · rintro (⟨_, hn⟩ | ⟨i, j, first, path, _⟩)
    · exact False.elim hn
    · cases path with
      | single a => exact ⟨_, rfl, first ▸ a⟩
      | cons _ h _ => exact False.elim h
  · rintro ⟨a, rfl, h⟩
    exact .inr ⟨p, p, rfl, .single h, rfl⟩

theorem accepts_alt (apart : X.Disjoint Y) :
    (X.alt Y).Accepts label w ↔ X.Accepts label w ∨ Y.Accepts label w := by
  constructor
  · rintro (⟨rfl, hx | hy⟩ | ⟨p, q, first, path, last⟩)
    · exact .inl (.inl ⟨rfl, hx⟩)
    · exact .inr (.inl ⟨rfl, hy⟩)
    · rcases first with hx | hy
      · obtain ⟨run, final⟩ := path.restrict (X.starts hx)
          (fun _ _ hi h => h.resolve_right (fun e => apart hi (Y.edge e).1))
        exact .inl (.inr ⟨p, q, hx, run, last.resolve_right (fun e => apart final (Y.ends e))⟩)
      · obtain ⟨run, final⟩ := path.restrict (Y.starts hy)
          (fun _ _ hi h => h.resolve_left (fun e => apart (X.edge e).1 hi))
        exact .inr (.inr ⟨p, q, hy, run, last.resolve_left (fun e => apart (X.ends e) final)⟩)
  · rintro ((⟨rfl, h⟩ | ⟨p, q, f, path, l⟩) | (⟨rfl, h⟩ | ⟨p, q, f, path, l⟩))
    · exact .inl ⟨rfl, .inl h⟩
    · exact .inr ⟨p, q, .inl f, path.lift (fun _ _ => Or.inl), .inl l⟩
    · exact .inl ⟨rfl, .inr h⟩
    · exact .inr ⟨p, q, .inr f, path.lift (fun _ _ => Or.inr), .inr l⟩

theorem accepts_cat (apart : X.Disjoint Y) :
    (X.cat Y).Accepts label w ↔ product (X.Accepts label) (Y.Accepts label) w := by
  constructor
  · rintro (⟨rfl, hx, hy⟩ | ⟨p, q, first, path, last⟩)
    · exact ⟨[], [], rfl, .inl ⟨rfl, hx⟩, .inl ⟨rfl, hy⟩⟩
    · have rightLast (hq : Y.support q) : Y.last q :=
        last.resolve_right (fun h => apart (X.ends h.2) hq)
      rcases first with f | ⟨hx, f⟩
      · rcases path.splitCat apart (X.starts f) with
          ⟨run, final⟩ | ⟨x, y, l, r, eq, left, hl, hr, right, final⟩
        · obtain ⟨hy, l⟩ := last.resolve_left (fun h => apart final (Y.ends h))
          exact ⟨w, [], (List.append_nil _).symm, .inr ⟨p, q, f, run, l⟩, .inl ⟨rfl, hy⟩⟩
        · exact ⟨x, y, eq, .inr ⟨p, l, f, left, hl⟩, .inr ⟨r, q, hr, right, rightLast final⟩⟩
      · obtain ⟨run, final⟩ := path.rightFactor apart (Y.starts f)
        exact ⟨[], w, rfl, .inl ⟨rfl, hx⟩, .inr ⟨p, q, f, run, rightLast final⟩⟩
  · rintro ⟨x, y, rfl, hx, hy⟩
    have left : ∀ ⦃i j⦄, X.follow i j → (X.cat Y).follow i j := fun _ _ => Or.inl
    have right : ∀ ⦃i j⦄, Y.follow i j → (X.cat Y).follow i j :=
      fun _ _ h => .inr (.inl h)
    rcases hx with ⟨rfl, hx⟩ | ⟨p, q, f, firstPath, l⟩ <;>
      rcases hy with ⟨rfl, hy⟩ | ⟨r, s, g, lastPath, k⟩
    · exact .inl ⟨rfl, hx, hy⟩
    · exact .inr ⟨r, s, .inr ⟨hx, g⟩, lastPath.lift right, .inl k⟩
    · rw [List.append_nil]
      exact .inr ⟨p, q, .inl f, firstPath.lift left, .inr ⟨hy, l⟩⟩
    · have bridge : (X.cat Y).follow q r := .inr (.inr ⟨l, g⟩)
      exact .inr ⟨p, s, .inl f, (firstPath.lift left).join bridge (lastPath.lift right), .inl k⟩

variable {empty : Prop}

/-- Cut a loop path at the first added edge. Every remaining factor is a
whole nonempty run of X. An edge that already belonged to X needs no cut. -/
private theorem splitLoop (path : Path (X.loop empty).follow label p w q)
    (last : X.last q) :
    ∃ x y r, w = x ++ y ∧ Path X.follow label p x r ∧ X.last r ∧
      Many (X.Accepts label) y := by
  induction path with
  | single a => exact ⟨[_], [], _, rfl, .single a, last, .nil⟩
  | @cons p q t a w letter link _ ih =>
    obtain ⟨x, y, r, eq, left, ending, tail⟩ := ih last
    rcases link with h | ⟨hl, hr⟩
    · subst w
      exact ⟨a :: x, y, r, rfl, .cons letter h left, ending, tail⟩
    · exact ⟨[a], x ++ y, p, by rw [eq]; rfl, .single letter, hl,
        .more (.inr ⟨q, r, hr, left, ending⟩) tail⟩

private theorem loopRun :
    (X.loop empty).Run label w ↔ product (X.Run label) (Many (X.Accepts label)) w := by
  constructor
  · rintro ⟨p, q, first, path, last⟩
    obtain ⟨x, y, r, eq, segment, ending, tail⟩ := splitLoop path last
    exact ⟨x, y, eq, ⟨p, r, first, segment, ending⟩, tail⟩
  · rintro ⟨x, y, rfl, head, tail⟩
    induction tail generalizing x with
    | nil =>
      rw [List.append_nil]
      obtain ⟨p, q, first, path, last⟩ := head
      exact ⟨p, q, first, path.lift (fun _ _ => Or.inl), last⟩
    | @more y z middle _ ih =>
      rcases middle with ⟨rfl, _⟩ | next
      · exact ih x head
      · obtain ⟨p, q, first, path, last⟩ := head
        obtain ⟨r, s, start, segment, ending⟩ := ih y next
        have link : (X.loop empty).follow q r := .inr ⟨last, start⟩
        have inner := path.lift (F := (X.loop empty).follow) (fun _ _ => Or.inl)
        exact ⟨p, s, first, inner.join link segment, ending⟩

theorem accepts_star : (X.loop True).Accepts label w ↔ Many (X.Accepts label) w := by
  constructor
  · rintro (⟨rfl, _⟩ | run)
    · exact .nil
    · obtain ⟨x, y, rfl, head, tail⟩ := loopRun.mp run
      exact .more (.inr head) tail
  · intro hw
    induction hw with
    | nil => exact .inl ⟨rfl, trivial⟩
    | @more x y head tail ih =>
      rcases head with ⟨rfl, _⟩ | run
      · exact ih
      · exact .inr (loopRun.mpr ⟨x, y, rfl, run, tail⟩)

theorem accepts_plus : (X.loop X.nullable).Accepts label w ↔
    product (X.Accepts label) (Many (X.Accepts label)) w := by
  constructor
  · rintro (⟨rfl, h⟩ | run)
    · exact ⟨[], [], rfl, .inl ⟨rfl, h⟩, .nil⟩
    · obtain ⟨x, y, eq, head, tail⟩ := loopRun.mp run
      exact ⟨x, y, eq, .inr head, tail⟩
  · rintro ⟨x, y, rfl, (⟨rfl, h⟩ | head), tail⟩
    · rcases accepts_star.mpr tail with ⟨rfl, _⟩ | run
      · exact .inl ⟨rfl, h⟩
      · exact .inr run
    · exact .inr (loopRun.mpr ⟨x, y, rfl, head, tail⟩)

theorem accepts_opt : X.opt.Accepts label w ↔ w = [] ∨ X.Accepts label w := by
  change ((w = [] ∧ True) ∨ X.Run label w) ↔ _
  unfold Accepts
  grind

end Fragment

/-- Main path theorem. For every label map and every word the paths
spell exactly the inductively defined language, including the empty word. -/
theorem Expr.path_language {e : Expr} (h : e.WellFormed) (label : Label α) :
    e.fragment.Accepts label = e.language label := by
  induction e with
  | zero => exact funext fun _ => propext Fragment.accepts_zero
  | eps => exact funext fun _ => propext Fragment.accepts_eps
  | leaf p => exact funext fun _ => propext Fragment.accepts_leaf
  | alt x y ix iy =>
    funext w
    exact propext ((Fragment.accepts_alt h.2.2).trans (by rw [ix h.1, iy h.2.1]; rfl))
  | cat x y ix iy =>
    funext w
    exact propext ((Fragment.accepts_cat h.2.2).trans (by rw [ix h.1, iy h.2.1]; rfl))
  | star x ih =>
    funext w
    exact propext (Fragment.accepts_star.trans (by rw [ih h]; rfl))
  | plus x ih =>
    funext w
    exact propext (Fragment.accepts_plus.trans (by rw [ih h]; rfl))
  | opt x ih =>
    funext w
    exact propext (Fragment.accepts_opt.trans (by rw [ih h]; rfl))

end Glushkov
