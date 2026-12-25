with Regpat_Syntax;         use Regpat_Syntax;
with Spark_Regpat.Codec;
with Spark_Regpat.Segments; use Spark_Regpat.Segments;
with Spark_Regpat.Paths;    use Spark_Regpat.Paths;
with Spark_Regpat.Atoms;    use Spark_Regpat.Atoms;

private package Spark_Regpat.Rules
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  One node in the ordered tree of matching decisions. A hit has
   --  finished *all* pending continuations.
   type Decision is (Reject, Hit, Single, Fork);
   type Edges is record
      Kind          : Decision;
      First, Second : Jump;
   end record;

   function Legal (S : State; W : Span; E : Edges) return Boolean
   is ((if E.Kind in Single | Fork
        then
          E.First.Dest.Pos in W.Lo .. W.Hi
          and Progress (S, E.First)
          and Forward (S, E.First))
       and then (if E.Kind = Fork
                 then
                   E.Second.Dest.Pos in W.Lo .. W.Hi
                   and Progress (S, E.Second)
                   and Forward (S, E.Second)))
   with Ghost => Static;

   function Cut (P : Pattern_Matcher; PC, Stop : Address) return Address
   is (if P.Alternation and PC < Stop
       then Find (P.Code, PC, Stop, Alternative)
       else Stop)
   with Inline;

   function Ordinary (H : Instruction) return Boolean
   is (H.Op in Literal .. Not_Boundary)
   with Inline;

   --  OPEN matches its complete body. The continuation follows the
   --  closing instruction, including any multiplier on that instruction.
   function Open_Rule
     (P : Pattern_Matcher; W : Span; T : Point; Inside : Address; E : Edges)
      return Boolean
   is (declare
         K : constant Address := Find (P.Code, Inside, T.Stop, Closing);
         Q : constant Multiplier := Codec.Decode (P.Code, K).Repeat;
       begin
         (if K = T.Stop
          then E.Kind = Reject
          else
            E.Kind = Single
            and then E.First
                     = ((Kind    => Group,
                         PC      => Inside,
                         Stop    => T.Stop,
                         Pos     => T.Pos,
                         Closing => K,
                         Tail    => Next (K, T.Stop, Codec.Decode (P.Code, K)),
                         Low     => Q.Low,
                         Lazy    => Q.Lazy,
                         High    =>
                           (if Q.High = Unlimited
                            then Wide (W.Hi - T.Pos) + Wide (Q.Low) + 1
                            else Wide (Q.High)),
                         Slot    =>
                           Character'Pos (Codec.Decode (P.Code, T.PC).Arg),
                         others  => <>),
                        Stay)))
   with Ghost => Static, Pre => Inside <= T.Stop and T.Pos <= W.Hi;

   --  After a nonempty copy we need at most one iteration per
   --  remaining byte, the mandatory copies, and one final empty match.
   --  Equal residual expressions can now share failures even if their
   --  prefixes used different numbers of copies.
   function Resume_Group (G : Point; Pos, Last : Natural) return Point
   is ((G
        with delta
          Pos  => Pos,
          High => Budget'Min (G.High, Wide (Last - Pos) + Wide (G.Low) + 1)))
   with Inline, Pre => Pos <= Last and G.Low <= Max_Repeat;

   --  A hit is possible only after all active continuations have
   --  completed. Pop records the capture even for an empty body.
   function Finish_Rule (W : Span; S : State; E : Edges) return Boolean
   is (if S.Top = 0
       then E.Kind = Hit
       else
         (declare
            G : constant Point := Head (S);
          begin
            (if G.Kind /= Group or else G.Tail not in G.PC .. G.Stop
             then E.Kind = Reject
             else
               E.Kind = Single
               and then E.First
                        = ((if G.Pos = S.Here.Pos and G.Low = 0
                            then Start (Chain, G.Tail, G.Stop, S.Here.Pos)
                            else Resume_Group (G, S.Here.Pos, W.Hi)),
                           Pop))))
   with Ghost => Static, Pre => Ready (S) and S.Here.Pos <= W.Hi;

   --  A required copy always enters the body. Optional copies split
   --  into a body with its continuation and a direct move to the tail.
   function Group_Rule (S : State; E : Edges) return Boolean
   is (declare
         T     : constant Point := S.Here;
         Enter : constant Jump :=
           (Start (Branch, T.PC, T.Closing, T.Pos), Push);
         Leave : constant Jump := (Start (Chain, T.Tail, T.Stop, T.Pos), Stay);
       begin
         (if T.Closing not in T.PC .. T.Stop
            or T.Tail not in T.Closing .. T.Stop
            or Wide (T.Low) > T.High
          then E.Kind = Reject
          elsif T.High = 0
          then E.Kind = Single and E.First = Leave
          elsif S.Top = S.Depth
          then E.Kind = Reject
          elsif T.Low > 0
          then E.Kind = Single and E.First = Enter
          else
            E.Kind = Fork
            and then E.First = (if T.Lazy then Leave else Enter)
            and then E.Second = (if T.Lazy then Enter else Leave)))
   with Ghost => Static;

   --  Enumerate exactly the endpoints of the accepted atom, starting
   --  at the preferred end. There is no search node for a singleton.
   function Resume
     (PC, Stop : Address; R : Progression; Lazy : Boolean) return Point
   is (if R.Bounds.Lo = R.Bounds.Hi
       then Start (Chain, PC, Stop, R.Bounds.Lo)
       else
         (Kind   => Probe,
          PC     => PC,
          Stop   => Stop,
          Pos    => (if Lazy then R.Bounds.Lo else R.Bounds.Hi),
          Goal   => (if Lazy then R.Bounds.Hi else R.Bounds.Lo),
          Step   => R.Step,
          others => <>))
   with Inline;

   function Atomic_Rule
     (P       : Pattern_Matcher;
      Data    : String;
      W       : Span;
      T       : Point;
      H       : Instruction;
      Backref : Span;
      E       : Edges) return Boolean
   is (declare
         R : constant Progression :=
           Endpoints (P, (T.PC, H, Backref), Data, W, T.Pos);
       begin
         (if R.Bounds = None
          then E.Kind = Reject
          else
            E.Kind = Single
            and then E.First
                     = (Resume
                          (Next (T.PC, T.Stop, H), T.Stop, R, H.Repeat.Lazy),
                        Stay)))
   with
     Ghost => Static,
     Pre   =>
       T.PC < T.Stop
       and then Within (Data, W, T.Pos)
       and then H.Repeat.Low <= H.Repeat.High;

   function Chain_Rule
     (P : Pattern_Matcher; Data : String; W : Span; S : State; E : Edges)
      return Boolean
   is (declare
         T : constant Point := S.Here;
         H : constant Instruction := Codec.Decode (P.Code, T.PC);
         A : constant Atom := (T.PC, H, None);
       begin
         (if T.PC >= T.Stop
          then Finish_Rule (W, S, E)
          elsif H.Op = Open
          then Open_Rule (P, W, T, Next (T.PC, T.Stop, H), E)
          elsif H.Op in Bar | Close
          then E.Kind = Reject
          elsif H.Op = Reference
          then
            Atomic_Rule (P, Data, W, T, H, Saved (S, Character'Pos (H.Arg)), E)
          else
            Atomic_Rule (P, Data, W, T, H, None, E)
            and then (if H.Repeat.Low > 0
                        and then not Accepts (P, A, Data, W, T.Pos)
                      then E.Kind = Reject
                      elsif H.Repeat = Once
                      then
                        E.Kind = Single
                        and then E.First
                                 = (Start
                                      (Chain,
                                       Next (T.PC, T.Stop, H),
                                       T.Stop,
                                       T.Pos + Width (A)),
                                    Stay))))
   with
     Ghost => Static,
     Pre   => Ready (S) and then Within (Data, W, S.Here.Pos);

   function Branch_Rule
     (P : Pattern_Matcher; S : State; E : Edges) return Boolean
   is (declare
         T : constant Point := S.Here;
         K : constant Address := Cut (P, T.PC, T.Stop);
       begin
         E.First = (Start (Chain, T.PC, K, T.Pos), Stay)
         and then (if K = T.Stop
                   then E.Kind = Single
                   else
                     E.Kind = Fork
                     and then E.Second
                              = (Start (Branch, K + 1, T.Stop, T.Pos), Stay)))
   with Ghost => Static;

   function Has_Next (T : Point; W : Span) return Boolean
   is (T.Goal in W.Lo .. W.Hi and then abs (T.Pos - T.Goal) >= T.Step)
   with Inline;

   function Retry (T : Point) return Point
   is ((T
        with delta
          Pos => (if T.Pos < T.Goal then T.Pos + T.Step else T.Pos - T.Step)))
   with
     Inline,
     Pre  => abs (T.Pos - T.Goal) >= T.Step,
     Post => abs (Retry'Result.Pos - T.Goal) < abs (T.Pos - T.Goal);

   function Probe_Rule (T : Point; W : Span; E : Edges) return Boolean
   is (E.First = (Start (Chain, T.PC, T.Stop, T.Pos), Stay)
       and then (if Has_Next (T, W)
                 then E.Kind = Fork and E.Second = (Retry (T), Stay)
                 else E.Kind = Single))
   with Ghost => Static;

   function Expand
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Edges
   with
     Pre  => Ready (S) and then Within (Data, W, S.Here.Pos),
     Post =>
       (Static =>
          Legal (S, W, Expand'Result)
          and then (if S.Here.Kind = Group then Group_Rule (S, Expand'Result))
          and then (if S.Here.Kind = Probe
                    then Probe_Rule (S.Here, W, Expand'Result))
          and then (if S.Here.Kind = Chain
                    then Chain_Rule (P, Data, W, S, Expand'Result))
          and then (if S.Here.Kind = Branch
                    then Branch_Rule (P, S, Expand'Result)));
end Spark_Regpat.Rules;
