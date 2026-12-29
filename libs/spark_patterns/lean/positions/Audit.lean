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

section
open Ada.Regexp_Sequences

-- Keep the distinguished position separate from the first token.
private def high : Token := ⟨.Letter', .Once', List.replicate 255 false ++ [true]⟩
#guard Active Start 0 && !Active Start 1 && !Active Start (-1)
#guard Test [high] 255 1 && !Test [high] 255 0 && !Test [high] 255 2
#guard !Contains [true] (-1) && !Contains (List.replicate 257 true) 256
private def first := Ada.Regexp_Effects.Leaf true false
#guard !Next_At [high] Start first [255] 0 1
#guard Next_At [high] Start first [255] 1 1
#guard !Next_At [high] Start first [255] 2 1
#guard Reached [high] [255] 0 == [true]
#guard Reached [high] [255] 1 == [false, true]
#guard Reached [high] [255] 2 == []
#guard Reached [high] [255] (-1) == []
#guard Reached [] [255] 1 == [false]
#guard Ada.Regexp_Sequences.Language [high] [255]
#guard !Ada.Regexp_Sequences.Language [high] [254]
#guard Ada.Regexp_Sequences.Language [] [0, 255]

-- The first group ends after slot 3. Its successor must consume the
-- second byte. This checks resumption as well as the previous frontier.
private def nested : List Token :=
  [⟨.Open', .Once', []⟩, high, ⟨.Close', .Once', []⟩, high]
#guard Reached nested [255, 255] 1 == [false, false, true, false, false]
#guard Reached nested [255, 255] 2 == [false, false, false, false, true]
#guard !Ada.Regexp_Sequences.Language nested [255]
#guard Ada.Regexp_Sequences.Language nested [255, 255]

end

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
#print axioms Ada.Regexp_Sequences.active_eq
#print axioms Ada.Regexp_Sequences.test_eq
#print axioms Ada.Regexp_Sequences.denotation_eq
#print axioms Ada.Regexp_Sequences.project_eq
#print axioms Ada.Regexp_Sequences.step_eq
#print axioms Ada.Regexp_Sequences.build_row_eq
#print axioms Ada.Regexp_Sequences.reached_outside
#print axioms Ada.Regexp_Sequences.reached_eq
#print axioms Ada.Regexp_Sequences.language_correct
#print axioms Ada.reached_sequences
#print axioms Ada.language_sequences
#print axioms Ada.project_pointwise
#print axioms Ada.language_pointwise
#print axioms Ada.denotation_eq
#print axioms Ada.move_eq
#print axioms Ada.reached_eq
#print axioms Ada.language_eq
#print axioms Ada.language_correct
#print axioms Ada.lemma_step
