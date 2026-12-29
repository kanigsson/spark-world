with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;
with Regexp_Syntax;      use Regexp_Syntax;
with Regexp_Effects;     use Regexp_Effects;

--  Logical views of the parsed code, input bytes and position frontier.
--  Token and input positions are one-based. Position zero in a frontier
--  is the initial state. Input elements are Ada characters.

package Regexp_Sequences
  with SPARK_Mode, Ghost => Static
is
   package Bits is new
     SPARK.Containers.Functional.Infinite_Sequences
       (Boolean,
        Use_Logical_Equality => True);

   type Token is record
      Op     : Kind;
      Repeat : Multiplier;
      Bytes  : Bits.Sequence;
   end record;

   package Tokens is new
     SPARK.Containers.Functional.Infinite_Sequences (Token);
   package Inputs is new
     SPARK.Containers.Functional.Infinite_Sequences (Character);

   --  Missing bits are false. No padding to a machine word is required.
   function Active (A : Bits.Sequence; I : Big_Natural) return Boolean
   is (I < Bits.Length (A) and then Bits.Get (A, I + 1));

   function Start return Bits.Sequence
   is ([True]);

   function Contains (Set : Bits.Sequence; C : Character) return Boolean
   is (Active (Set, To_Big_Integer (Character'Pos (C))));

   function Test
     (Code : Tokens.Sequence; C : Character; I : Big_Natural) return Boolean
   is (if I >= 1 and then I <= Tokens.Length (Code)
       then
         (declare
            Item : constant Token := Tokens.Get (Code, I);
          begin
            Item.Op = Letter and then Contains (Item.Bytes, C))
       else False);

   --  E is the effect projected at output position I by the grammar fold.
   function Next_Bit
     (Code : Tokens.Sequence;
      A    : Bits.Sequence;
      E    : Effect;
      C    : Character;
      I    : Big_Natural) return Boolean
   is (Intersect (Eligible (E, Active (A, 0)), Test (Code, C, I)));

   function Next_At
     (Code : Tokens.Sequence;
      A    : Bits.Sequence;
      E    : Effect;
      Text : Inputs.Sequence;
      N    : Big_Positive;
      I    : Big_Natural) return Boolean
   is (N <= Inputs.Length (Text)
       and then Next_Bit (Code, A, E, Inputs.Get (Text, N), I));

   type Fragment is record
      Value   : Effect;
      Through : Big_Natural;
   end record;

   --  Fold a group at output position J. Offset counts consumed tokens.
   --  When resuming after an opening token at I, the child has consumed
   --  at least I tokens. Max makes progress explicit even without a
   --  postcondition. The correspondence proof shows it never changes
   --  the returned offset.
   function Denotation
     (Code      : Tokens.Sequence;
      A         : Bits.Sequence;
      J, Offset : Big_Natural;
      Sum, Term : Effect) return Fragment
   is (if Offset >= Tokens.Length (Code)
       then (Choose (Sum, Term), Offset)
       else
         (declare
            I : constant Big_Positive := Offset + 1;
            T : constant Token := Tokens.Get (Code, I);
          begin
            (case T.Op is
               when Letter =>
                 Denotation
                   (Code,
                    A,
                    J,
                    I,
                    Sum,
                    Join
                      (Term,
                       Multiply (Leaf (J = I, Active (A, I)), T.Repeat))),
               when Open   =>
                 (declare
                    Child : constant Fragment :=
                      Denotation (Code, A, J, I, None, Epsilon);
                  begin
                    Denotation
                      (Code,
                       A,
                       J,
                       Max (I, Child.Through),
                       Sum,
                       Join (Term, Child.Value))),
               when Close  => (Multiply (Choose (Sum, Term), T.Repeat), I),
               when Bar    =>
                 Denotation (Code, A, J, I, Choose (Sum, Term), Epsilon))))
   with
     Subprogram_Variant =>
       (Decreases => Max (Tokens.Length (Code) - Offset, 0));

   function Project
     (Code : Tokens.Sequence; A : Bits.Sequence; J : Big_Natural) return Effect
   is (declare
         Root : constant Fragment := Denotation (Code, A, J, 0, None, Epsilon);
       begin
         Root.Value);

   --  After a move the start position is inactive. Append slots 1 .. I
   --  in token order, without padding the last machine word.
   function Build_Row
     (Code : Tokens.Sequence;
      A    : Bits.Sequence;
      Text : Inputs.Sequence;
      N    : Big_Positive;
      I    : Big_Natural) return Bits.Sequence
   is (if I = 0
       then [False]
       else
         Bits.Add
           (Build_Row (Code, A, Text, N, I - 1),
            Next_At (Code, A, Project (Code, A, I), Text, N, I)))
   with Subprogram_Variant => (Decreases => I);

   --  A prefix longer than the text has no active positions.
   function Reached
     (Code : Tokens.Sequence; Text : Inputs.Sequence; N : Big_Natural)
      return Bits.Sequence
   is (if N > Inputs.Length (Text)
       then Bits.Empty_Sequence
       elsif N = 0
       then Start
       else
         Build_Row
           (Code, Reached (Code, Text, N - 1), Text, N, Tokens.Length (Code)))
   with Subprogram_Variant => (Decreases => N);

   --  GNAT's empty pattern accepts every input.
   function Accepting
     (Code : Tokens.Sequence; A : Bits.Sequence; E : Effect) return Boolean
   is (Tokens.Length (Code) = 0 or else Final (E, Active (A, 0)));

   function Language
     (Code : Tokens.Sequence; Text : Inputs.Sequence) return Boolean
   is (declare
         A : constant Bits.Sequence :=
           Reached (Code, Text, Inputs.Length (Text));
       begin
         Accepting (Code, A, Project (Code, A, 0)));
end Regexp_Sequences;
