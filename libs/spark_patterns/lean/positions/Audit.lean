import Correspondence

open Glushkov

-- Reusing a leaf index in a concatenation admits a spurious one-letter path.
-- The grammar traversal prevents this case by deriving positions from offsets.
example (a : UInt8) :
    let e := Expr.cat (.leaf 1) (.leaf 1)
    let label : Label UInt8 := fun _ _ => true
    e.fragment.Accepts label [a] ∧ ¬e.language label [a] := by
  constructor
  · exact .inr ⟨1, 1, .inl rfl, .single rfl, .inl rfl⟩
  · rintro ⟨x, y, eq, ⟨_, rfl, _⟩, ⟨_, rfl, _⟩⟩
    simp at eq

-- (a|b)+x?
private def group : Code Char :=
  [.opening, .letter (· == 'a') .once, .bar, .letter (· == 'b') .once,
   .close .plus, .letter (· == 'x') .maybe]

#guard language group ['a', 'b', 'x']
#guard !language group ['x']
#guard language (.letter (fun _ => true) .star :: group) ['!', 'b']
#guard language [] ['!']

-- The final leaf occupies bit zero in chunk one. The preceding bars each
-- finish an empty alternative, as allowed by the glob group traversal.
private def boundary : Code Char :=
  [.opening] ++ List.replicate 62 .bar ++ [.letter (· == 'x') .once, .close .once]

#guard language boundary ['x']
#guard language boundary []
#guard !language boundary ['y']

#print axioms Glushkov.Expr.path_language
#print axioms Glushkov.Expr.projects
#print axioms Glushkov.Expr.frontier
#print axioms Glushkov.Expr.test_correct
#print axioms Glushkov.Respects.denote
#print axioms Glushkov.interpreted_wellFormed
#print axioms Glushkov.consumes_all
#print axioms Glushkov.project_fields
#print axioms Glushkov.reached_succ
#print axioms Glushkov.reached_bit
#print axioms Glushkov.language_correct
#print axioms Ada.Regexp_Effects.respects
#print axioms Ada.Regexp_Effects.advance_eq
#print axioms Ada.Regexp_Effects.language_correct
#print axioms Ada.project_pointwise
#print axioms Ada.language_pointwise
#print axioms Ada.denotation_eq
#print axioms Ada.move_eq
#print axioms Ada.reached_eq
#print axioms Ada.language_eq
#print axioms Ada.language_correct
#print axioms Ada.lemma_step
