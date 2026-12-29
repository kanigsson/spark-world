with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;
with Regexp_Syntax;      use Regexp_Syntax;
with Regexp_Effects;     use Regexp_Effects;

--  Logical views of the parsed code, input bytes and position frontier.
--  Token and input positions are one-based. Position zero in a frontier
--  is the initial state. Byte numbers start at zero as well.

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
     SPARK.Containers.Functional.Infinite_Sequences (Big_Integer);

   --  Missing bits are false. No padding to a machine word is required.
   function Active (A : Bits.Sequence; I : Big_Integer) return Boolean
   is (I >= 0 and then I < Bits.Length (A) and then Bits.Get (A, I + 1));

   function Start return Bits.Sequence
   is ([True]);

   function Contains (Set : Bits.Sequence; C : Big_Integer) return Boolean
   is (C < 256 and then Active (Set, C));

   function Test (Code : Tokens.Sequence; C, I : Big_Integer) return Boolean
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
      C, I : Big_Integer) return Boolean
   is (Intersect (Eligible (E, Active (A, 0)), Test (Code, C, I)));

   function Next_At
     (Code : Tokens.Sequence;
      A    : Bits.Sequence;
      E    : Effect;
      Text : Inputs.Sequence;
      N, I : Big_Integer) return Boolean
   is (N >= 1
       and then N <= Inputs.Length (Text)
       and then Next_Bit (Code, A, E, Inputs.Get (Text, N), I));

   --  GNAT's empty pattern accepts every input.
   function Accepting
     (Code : Tokens.Sequence; A : Bits.Sequence; E : Effect) return Boolean
   is (Tokens.Length (Code) = 0 or else Final (E, Active (A, 0)));
end Regexp_Sequences;
