--  A bit-sliced transition. Fields, old values, guards, ordered check
--  failures and next-state values are vectors of references into one
--  straight-line Boolean program. Node zero is false. Odd references
--  complement their operand. The prefix contains choices and state.

package Transitions
  with SPARK_Mode, Always_Terminates
is
   subtype Index is Natural range 0 .. 65_535;
   subtype Ref is Natural range 0 .. 2 * Index'Last + 1;
   type Operation is (Source, Both, Either);
   type Expression is record
      Op   : Operation;
      X, Y : Ref;
   end record;
   type Program is array (Index range <>) of Expression;
   type Values is array (Index range <>) of Boolean;
   type Gate is record
      Left, Right : Ref;
   end record;
   type Network is array (Index range <>) of Gate;

   function Valid (P : Program; Last_Source : Index) return Boolean
   is (P'First = 0
       and then Last_Source in P'Range
       and then (for all I in P'Range =>
                   (if I <= Last_Source
                    then P (I).Op = Source and P (I).X = 0 and P (I).Y = 0
                    else
                      P (I).Op /= Source
                      and P (I).X / 2 < I
                      and P (I).Y / 2 < I)));

   function Read (V : Values; R : Ref) return Boolean
   is (V (R / 2) xor (R mod 2 = 1))
   with Pre => R / 2 in V'Range;

   function Computes (P : Program; V : Values; I : Index) return Boolean
   is (case P (I).Op is
         when Source => I /= 0 or else not V (0),
         when Both   => V (I) = (Read (V, P (I).X) and Read (V, P (I).Y)),
         when Either => V (I) = (Read (V, P (I).X) or Read (V, P (I).Y)))
   with
     Pre =>
       P'First = 0
       and then V'First = 0
       and then P'Last = V'Last
       and then I in P'Range
       and then P (I).X / 2 in P'Range
       and then P (I).Y / 2 in P'Range;

   procedure Interpret (P : Program; Last_Source : Index; V : in out Values)
   with
     Pre  => Valid (P, Last_Source) and V'First = 0 and V'Last = P'Last,
     Post =>
       (for all I in 1 .. Last_Source => V (I) = V'Old (I))
       and then (for all I in P'Range => Computes (P, V, I));

   --  An OR has inverted physical polarity. Negate both of its inputs
   --  after accounting for the polarity of each producing instruction.
   function Encode (P : Program; R : Ref; Flip : Boolean := False) return Ref
   is (2
       * (R / 2)
       + Boolean'Pos ((R mod 2 = 1) xor (P (R / 2).Op = Either) xor Flip))
   with Pre => R / 2 in P'Range, Post => Encode'Result / 2 = R / 2;

   function Translation (P : Program; G : Gate; I : Index) return Boolean
   is (G.Left = Encode (P, P (I).X, P (I).Op = Either)
       and G.Right = Encode (P, P (I).Y, P (I).Op = Either)
       and G.Left / 2 < I
       and G.Right / 2 < I)
   with
     Pre =>
       I in P'Range

       and then P (I).X / 2 in P'Range
       and then P (I).Y / 2 in P'Range;

   procedure Compile (P : Program; Last_Source : Index; G : out Network)
   with
     Pre  => Valid (P, Last_Source) and G'First = 0 and G'Last = P'Last,
     Post =>
       (for all I in Last_Source + 1 .. P'Last => Translation (P, G (I), I));

   --  A change of polarity is its own inverse, so the same map constructs
   --  a physical assignment from a step and decodes an arbitrary witness.
   function Convert (P : Program; V : Values) return Values
   with
     Pre  => P'First = 0 and V'First = 0 and V'Last = P'Last,
     Post =>
       Convert'Result'First = 0
       and then Convert'Result'Last = P'Last
       and then (for all I in P'Range =>
                   Convert'Result (I) = (V (I) xor (P (I).Op = Either)));

   function Satisfies (G : Network; W : Values; I : Index) return Boolean
   is (W (I) = (Read (W, G (I).Left) and Read (W, G (I).Right)))
   with
     Pre =>
       I in G'Range
       and then I in W'Range
       and then G (I).Left / 2 in W'Range
       and then G (I).Right / 2 in W'Range;

   --  Pointwise iff for every equation, with no assumption that either
   --  assignment is a model. Observation can be any bit of any field,
   --  including a latch update, the legal-successor flag or a violation.
   procedure Correspondence
     (P           : Program;
      Last_Source : Index;
      G           : Network;
      V, W        : Values;
      I           : Index;
      Observation : Ref)
   with
     Ghost,
     Pre  =>
       Valid (P, Last_Source)
       and then G'First = 0
       and then G'Last = P'Last
       and then V'First = 0
       and then V'Last = P'Last
       and then W'First = 0
       and then W'Last = P'Last
       and then I in Last_Source + 1 .. P'Last
       and then Translation (P, G (I), I)
       and then Observation / 2 in P'Range
       and then (for all J in P'Range =>
                   W (J) = (V (J) xor (P (J).Op = Either))),
     Post =>
       Computes (P, V, I) = Satisfies (G, W, I)
       and then Read (V, Observation) = Read (W, Encode (P, Observation))
       and then (for all J in 0 .. Last_Source => W (J) = V (J));

   --  The last source is the live latch. Only a successful call can
   --  continue a prefix. A failed entry check can report a violation
   --  even when evaluating the precondition did not produce True.
   function Negate (R : Ref) return Ref
   is (if R mod 2 = 0 then R + 1 else R - 1)
   with Post => Negate'Result / 2 = R / 2;

   procedure Close_Step
     (P : in out Program; Live : Index; Admitted, Failure, Hit : Ref)
   with
     Pre  =>
       P'First = 0
       and then Live > 0
       and then Live + 3 <= P'Last
       and then Admitted / 2 < P'Last - 2
       and then Failure / 2 < P'Last - 2
       and then Hit / 2 < P'Last - 2,
     Post =>
       P (P'Last - 2) = (Both, 2 * Live, Admitted)
       and then P (P'Last - 1) = (Both, 2 * (P'Last - 2), Negate (Failure))
       and then P (P'Last) = (Both, 2 * (P'Last - 2), Hit)
       and then (for all J in 0 .. P'Last - 3 => P (J) = P'Old (J));

   --  Logical fields are bit vectors. A field can be a scalar, a flattened
   --  composite or a tuple of all state updates and return observations.
   type Field is array (Index range <>) of Ref;
   function Fits (F : Field; Last : Index) return Boolean
   is (for all R of F => R / 2 <= Last);

   function Lower (P : Program; F : Field) return Field
   with
     Pre  => P'First = 0 and then P'Last in Index and then Fits (F, P'Last),
     Post =>
       Lower'Result'First = F'First
       and then Lower'Result'Last = F'Last
       and then Fits (Lower'Result, P'Last)
       and then (for all I in F'Range => Lower'Result (I) = Encode (P, F (I)));

   function Step (P : Program; V : Values; Live : Index) return Boolean
   is (not V (0)
       and then (for all J in Live + 1 .. P'Last => Computes (P, V, J)))
   with Pre => Valid (P, Live) and then V'First = 0 and then V'Last = P'Last;

   function Circuit_Step (G : Network; W : Values; Live : Index) return Boolean
   is (not W (0)
       and then (for all J in Live + 1 .. G'Last => Satisfies (G, W, J)))
   with
     Pre =>
       G'First = 0
       and then W'First = 0
       and then W'Last = G'Last
       and then Live in G'Range
       and then (for all J in Live + 1 .. G'Last =>
                   G (J).Left / 2 < J and G (J).Right / 2 < J);

   procedure Step_Equivalence
     (P                      : Program;
      G                      : Network;
      V, W                   : Values;
      Live                   : Index;
      Admitted, Failure, Hit : Ref;
      Observations           : Field)
   with
     Ghost,
     Pre  =>
       Valid (P, Live)
       and then Live > 0
       and then Live + 3 <= P'Last
       and then P (P'Last - 2) = (Both, 2 * Live, Admitted)
       and then P (P'Last - 1) = (Both, 2 * (P'Last - 2), Negate (Failure))
       and then P (P'Last) = (Both, 2 * (P'Last - 2), Hit)
       and then Admitted / 2 < P'Last - 2
       and then Failure / 2 < P'Last - 2
       and then Hit / 2 < P'Last - 2
       and then Fits (Observations, P'Last)
       and then G'First = 0
       and then G'Last = P'Last
       and then V'First = 0
       and then V'Last = P'Last
       and then W'First = 0
       and then W'Last = P'Last
       and then (for all I in Live + 1 .. P'Last => Translation (P, G (I), I))
       and then (for all J in P'Range =>
                   W (J) = (V (J) xor (P (J).Op = Either))),
     Post =>
       Step (P, V, Live) = Circuit_Step (G, W, Live)
       and then (for all J in 0 .. Live => V (J) = W (J))
       and then (for all J in Observations'Range =>
                   Read (V, Observations (J))
                   = Read (W, Lower (P, Observations) (J)))
       and then (if Step (P, V, Live)
                 then
                   W (P'Last - 1)
                   = (V (Live)
                      and Read (V, Admitted)
                      and not Read (V, Failure))
                   and W (P'Last)
                       = (V (Live) and Read (V, Admitted) and Read (V, Hit)));
end Transitions;
