with Regpat_Syntax;      use Regpat_Syntax;
with Spark_Regpat.Atoms; use Spark_Regpat.Atoms;

private package Spark_Regpat.Paths
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  A point is a pending expression and the next byte in the subject.
   --  BRANCH tries alternatives, CHAIN concatenates items, GROUP repeats a
   --  subexpression and PROBE enumerates endpoints of a repeated atom.
   type Form is (Branch, Chain, Group, Probe);
   subtype Budget is Wide range 0 .. Wide (Natural'Last) + Max_Repeat + 1;
   type Point is record
      Kind          : Form := Branch;
      PC, Stop      : Address := 0;
      Pos           : Natural := 0;
      --  GROUP matches [PC, Closing) and continues at Tail. A suspended
      --  group's Pos remembers the offset before the current iteration.
      Closing, Tail : Address := 0;
      Slot          : Group_Number := 0;
      Low           : Natural range 0 .. Max_Repeat := 0;
      High          : Budget := 0;
      Lazy          : Boolean := False;
      --  PROBE starts the continuation at Pos, then moves Step bytes
      --  towards Goal on each subsequent attempt.
      Goal          : Natural := 0;
      Step          : Positive := 1;
   end record;
   --  Keep a saved point to 32 bytes on the native target. In particular,
   --  High can exceed Natural'Last but still fits in an unsigned word.
   --  Each deferred choice saves the pending point and all group frames.
   for Point use
     record
       High at 0 range 0 .. 31;
       Pos at 4 range 0 .. 31;
       Goal at 8 range 0 .. 31;
       Step at 12 range 0 .. 31;
       PC at 16 range 0 .. 15;
       Stop at 18 range 0 .. 15;
       Closing at 20 range 0 .. 15;
       Tail at 22 range 0 .. 15;
       Low at 24 range 0 .. 15;
       Kind at 26 range 0 .. 7;
       Slot at 27 range 0 .. 7;
       Lazy at 28 range 0 .. 7;
     end record;

   function Start (Kind : Form; PC, Stop : Address; Pos : Natural) return Point
   is ((Kind => Kind, PC => PC, Stop => Stop, Pos => Pos, others => <>))
   with Inline;

   function Suspended (T : Point) return Point
   is ((T with delta High => T.High - 1, Low => Natural'Max (T.Low - 1, 0)))
   with Pre => T.High > 0, Inline;

   type Frame_Array is array (Positive range <>) of Point;
   type Registers is array (Positive range <>) of Span;
   type State
     (Depth : Address;
      Count : Group_Number)
   is record
      Here     : Point;
      Top      : Address := 0;
      Frames   : Frame_Array (1 .. Depth);
      Captures : Registers (1 .. Count);
   end record;

   function Ready (S : State) return Boolean
   is (S.Top <= S.Depth)
   with Inline;

   function Initial (P : Pattern_Matcher; Pos : Natural) return State
   is ((Depth  => P.Peak,
        Count  => P.Count,
        Here   => Start (Branch, 0, P.Used, Pos),
        others => <>))
   with Inline;

   function Saved (S : State; Slot : Group_Number) return Span
   is (if Slot in S.Captures'Range then S.Captures (Slot) else None)
   with Inline;
   function Head (S : State) return Point
   is (S.Frames (S.Top))
   with Inline, Pre => Ready (S) and S.Top > 0;

   type Operation is (Stay, Push, Pop);
   type Jump is record
      Dest : Point;
      Edit : Operation := Stay;
   end record;
   function Can_Apply (S : State; J : Jump) return Boolean
   is (Ready (S)
       and then (case J.Edit is
                   when Stay => True,
                   when Push => S.Top < S.Depth and S.Here.High > 0,
                   when Pop  => S.Top > 0))
   with Inline;

   --  The declarative state update also specifies rollback. Both children
   --  of a fork are evaluated from the same state.
   function Updated (S : State; J : Jump) return State
   is ((S
        with delta
          Here     => J.Dest,
          Top      =>
            (case J.Edit is
               when Stay => S.Top,
               when Push => S.Top + 1,
               when Pop  => S.Top - 1),
          Frames   =>
            (if J.Edit = Push
             then (S.Frames with delta S.Top + 1 => Suspended (S.Here))
             else S.Frames),
          Captures =>
            (if J.Edit = Pop and then Head (S).Slot in S.Captures'Range
             then
               (S.Captures
                with delta Head (S).Slot => (Head (S).Pos, S.Here.Pos))
             else S.Captures)))
   with
     Ghost => Static,
     Pre   => Can_Apply (S, J),
     Post  =>
       Ready (Updated'Result)
       and Updated'Result.Here = J.Dest
       and Updated'Result.Count = S.Count
       and Updated'Result.Depth = S.Depth;

   function Identical (L, R : State) return Boolean
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   procedure Lemma_Same (L, R : State)
   with Ghost => Static, Pre => L = R, Post => Identical (L, R);

   procedure Apply (S : in out State; J : Jump)
   with Inline, Pre => Can_Apply (S, J), Post => Ready (S) and S.Here = J.Dest;
   pragma Postcondition (Static => Identical (S, Updated (S'Old, J)));

   --  Local ordering for the termination proof. Changing the byte
   --  interval takes precedence over changing the multiplier.
   function Size (T : Point) return Address
   is (Natural'Max (T.Stop - T.PC, 0))
   with Ghost => Static;
   Base : constant := 2**35;
   function Factor (T : Point) return Wide
   is (case T.Kind is
         when Branch => 4,
         when Chain  => 3,
         when Group  => 5 * (1 + T.High),
         when Probe  => 5 * (1 + Wide (abs (T.Goal - T.Pos))))
   with Ghost => Static, Post => Factor'Result in 3 .. Base - 1;

   function Below (L, R : Point) return Boolean
   is (Size (L) < Size (R)
       or else (Size (L) = Size (R) and Factor (L) < Factor (R)))
   with Ghost => Static;

   --  A pending probe may retreat to its other endpoint. Both
   --  endpoints remain beyond every capture already committed.
   function Floor (T : Point) return Natural
   is (if T.Kind = Probe then Natural'Min (T.Pos, T.Goal) else T.Pos)
   with Ghost => Static;
   function Forward (S : State; J : Jump) return Boolean
   is (Floor (J.Dest) >= Floor (S.Here)
       and then (if J.Edit /= Stay then Floor (J.Dest) >= S.Here.Pos))
   with Ghost => Static;

   function Progress (S : State; J : Jump) return Boolean
   is (Can_Apply (S, J)
       and then (case J.Edit is
                   when Stay => Below (J.Dest, S.Here),
                   when Push =>
                     S.Here.Kind = Group
                     and J.Dest.Kind = Branch
                     and Size (J.Dest) <= Size (S.Here),
                   when Pop  => not Below (Head (S), J.Dest)))
   with Ghost => Static;
end Spark_Regpat.Paths;
