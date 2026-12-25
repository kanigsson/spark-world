with Spark_Regpat.Guards; use Spark_Regpat.Guards;
with Spark_Regpat.Order;  use Spark_Regpat.Order;

package body Spark_Regpat.Prefixes
  with SPARK_Mode
is
   procedure Open_Chain
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural)
   is
      S : constant State := Initial (P, Base);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      pragma Assert (E.Kind = Single);
      pragma Assert (Identical (Child (S, E.First), New_Path (P, 0, Base)));
   end Open_Chain;

   procedure End_Chain
     (P : Pattern_Matcher; Data : String; W : Span; Pos : Natural) is
   begin
      pragma
        Assert (Expand (P, Data, W, New_Path (P, P.Used, Pos)).Kind = Hit);
   end End_Chain;

   function Literal_Hit
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural) return Boolean
   is (Pos < W.Hi
       and then Pattern_Bytes.Fold
                  (Pattern_Bytes.Byte (Data, Pos), Caseless (P.Flags))
                = Character'Val (Read (P.Code, PC + 1)));

   procedure Consume_Literal
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural;
      Ch   : Character)
   is
      S : constant State := New_Path (P, PC, Pos);
      H : constant Instruction := (Literal, Ch, Once);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if Accepts (P, (PC, H, None), Data, W, Pos) then
         pragma Assert (E.Kind = Single);
         pragma
           Assert
             (Identical
                (Child (S, E.First), New_Path (P, PC + Cost (H), Pos + 1)));
      else
         pragma Assert (E.Kind = Reject);
      end if;
   end Consume_Literal;

   procedure Consume
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural)
   is
      H : constant Instruction := Decode (P.Code, PC);
   begin
      pragma Assert (Plain (H) and Cost (H) = 1);
      Consume_Literal (P, Data, W, PC, Pos, H.Arg);
   end Consume;

   procedure Check_Anchor
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural)
   is
      S : constant State := New_Path (P, PC, Pos);
      H : constant Instruction := Decode (P.Code, PC);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      pragma Assert (H.Repeat = Once and Cost (H) = 1);
      pragma
        Assert
          (Anchor (P, Data, PC, Pos)
             = Accepts (P, (PC, H, None), Data, W, Pos));
      if Anchor (P, Data, PC, Pos) then
         pragma Assert (E.Kind = Single);
         pragma
           Assert (Identical (Child (S, E.First), New_Path (P, PC + 1, Pos)));
      else
         pragma Assert (E.Kind = Reject);
      end if;
   end Check_Anchor;

   function Via
     (P : Pattern_Matcher; Data : String; W : Span; T : Point) return Verdict
   is (Solve (P, Data, W, (P.Peak, P.Count, T, others => <>)))
   with Ghost => Static, Pre => Within (Data, W, T.Pos);

   function Probe_At
     (P : Pattern_Matcher; PC : Address; Pos, Goal : Natural) return Point
   is ((Kind   => Probe,
        PC     => PC,
        Stop   => P.Used,
        Pos    => Pos,
        Goal   => Goal,
        others => <>))
   with Ghost => Static;

   function Attempt
     (P         : Pattern_Matcher;
      Data      : String;
      W         : Span;
      PC        : Address;
      Pos, Goal : Natural) return Verdict
   is (Via (P, Data, W, Probe_At (P, PC, Pos, Goal)))
   with Ghost => Static, Pre => Within (Data, W, Pos);

   function Closer (Pos, Goal : Natural) return Natural
   is (if Pos < Goal then Pos + 1 else Pos - 1)
   with
     Inline,
     Pre  => Pos /= Goal,
     Post =>
       abs (Closer'Result - Goal) < abs (Pos - Goal)
       and then Closer'Result
                in Natural'Min (Pos, Goal) .. Natural'Max (Pos, Goal);

   procedure Step_Probe
     (P         : Pattern_Matcher;
      Data      : String;
      W         : Span;
      PC        : Address;
      Pos, Goal : Natural;
      Viable    : Boolean)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Pos)
       and then Within (Data, W, Goal)
       and then (if not Viable
                 then Same (From_PC (P, Data, W, PC, Pos), Miss)),
     Post  =>
       (declare
          V : constant Verdict := Attempt (P, Data, W, PC, Pos, Goal);
        begin
          (if Viable
           then Refines (P, Data, W, V, PC, (True, Pos, Pos = Goal))
           elsif Pos = Goal
           then Same (V, Miss)
           else Same (V, Attempt (P, Data, W, PC, Closer (Pos, Goal), Goal))))
   is
      S : constant State :=
        (P.Peak, P.Count, Probe_At (P, PC, Pos, Goal), others => <>);
      E : constant Edges := Expand (P, Data, W, S);
      C : constant State := Child (S, E.First);
   begin
      pragma Assert (E.First = (Start (Chain, PC, P.Used, Pos), Stay));
      Lemma_Same (C, New_Path (P, PC, Pos));
      if not Viable then
         if Pos /= Goal then
            pragma Assert (E.Kind = Fork);
            pragma
              Assert
                (Identical
                   (Child (S, E.Second),
                    (P.Peak,
                     P.Count,
                     Probe_At (P, PC, Closer (Pos, Goal), Goal),
                     others => <>)));
         end if;
      end if;
   end Step_Probe;

   --  If this endpoint works, every lower-priority endpoint
   --  is immaterial. The caller records a checkpoint before committing.
   procedure Try_First
     (P           : Pattern_Matcher;
      Data        : String;
      W           : Span;
      PC          : Address;
      First, Goal : Natural)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, First)
       and then Within (Data, W, Goal)
       and then First /= Goal,
     Post  =>
       Refines
         (P,
          Data,
          W,
          Attempt (P, Data, W, PC, First, Goal),
          PC,
          (True, First, False))
   is
      S : constant State :=
        (P.Peak, P.Count, Probe_At (P, PC, First, Goal), others => <>);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      pragma Assert (E.Kind = Fork);
      Lemma_Same (Child (S, E.First), New_Path (P, PC, First));
   end Try_First;

   --  A literal run after a repeated atom must match at the chosen
   --  offset. A partial match would force an expensive retry in the
   --  general interpreter. Checking the whole run cannot discard a hit.
   function Compatible
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural) return Boolean
   with
     Inline,
     Pre  => Within (Data, W, Pos) and then not Caseless (P.Flags),
     Post =>
       (Static =>
          (if not Compatible'Result
           then Same (From_PC (P, Data, W, PC, Pos), Miss)))
   is
      J : Address := PC;
      K : Natural := Pos;
   begin
      while J < P.Used and then Read (P.Code, J + 1) >= 32 loop
         pragma Loop_Variant (Increases => J);
         pragma Loop_Invariant (Within (Data, W, K));
         pragma
           Loop_Invariant
             (Static =>
                Same
                  (From_PC (P, Data, W, PC, Pos), From_PC (P, Data, W, J, K)));
         Consume (P, Data, W, J, K);
         if K = W.Hi
           or else Pattern_Bytes.Byte (Data, K)
                   /= Character'Val (Read (P.Code, J + 1))
         then
            return False;
         end if;
         J := J + 1;
         K := K + 1;
      end loop;
      --  A following anchor costs no input. For example, the first
      --  a in aa satisfies the literal in a*?a$ but fails the anchor.
      if J < P.Used
        and then Read (P.Code, J + 1) in Assertion_Tag
        and then (P.Flags and Multiple_Lines) = 0
      then
         Check_Anchor (P, Data, W, J, K);
         return Anchor (P, Data, J, K);
      end if;
      return True;
   end Compatible;

   function Preferred
     (P           : Pattern_Matcher;
      Data        : String;
      W           : Span;
      PC          : Address;
      First, Goal : Natural) return Candidate
   with
     Inline,
     Pre  => Within (Data, W, First) and Within (Data, W, Goal),
     Post =>
       (Static =>
          Refines
            (P,
             Data,
             W,
             Attempt (P, Data, W, PC, First, Goal),
             PC,
             Preferred'Result))
   is
      Pos : Natural := First;
   begin
      if PC < P.Used
        and then Read (P.Code, PC + 1) >= 32
        and then not Caseless (P.Flags)
      then
         loop
            pragma Loop_Invariant (Within (Data, W, Pos));
            pragma
              Loop_Invariant
                (Static =>
                   Same
                     (Attempt (P, Data, W, PC, First, Goal),
                      Attempt (P, Data, W, PC, Pos, Goal)));
            pragma Loop_Variant (Decreases => abs (Pos - Goal));
            if Compatible (P, Data, W, PC, Pos) then
               Step_Probe (P, Data, W, PC, Pos, Goal, True);
               return (True, Pos, Pos = Goal);
            end if;
            Step_Probe (P, Data, W, PC, Pos, Goal, False);
            if Pos = Goal then
               return (False, others => <>);
            end if;
            Pos := Closer (Pos, Goal);
         end loop;
      end if;
      declare
         F : constant Filter := Inspect (P, PC, P.Used, Chain);
      begin
         loop
            pragma Loop_Invariant (Within (Data, W, Pos));
            pragma
              Loop_Invariant
                (Static =>
                   Same
                     (Attempt (P, Data, W, PC, First, Goal),
                      Attempt (P, Data, W, PC, Pos, Goal)));
            pragma Loop_Variant (Decreases => abs (Pos - Goal));
            if Possible (P, Data, W, Pos, F) then
               Step_Probe (P, Data, W, PC, Pos, Goal, True);
               return (True, Pos, Pos = Goal);
            end if;
            Reject_At (P, Data, W, New_Path (P, PC, Pos));
            Step_Probe (P, Data, W, PC, Pos, Goal, False);
            if Pos = Goal then
               return (False, others => <>);
            end if;
            Pos := Closer (Pos, Goal);
         end loop;
      end;
   end Preferred;

   procedure Step_Atom
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      PC    : Address;
      Pos   : Natural;
      H     : Instruction;
      After : Address;
      R     : Progression)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Pos)
       and then PC < P.Used
       and then H = Decode (P.Code, PC)
       and then Ordinary (H)
       and then After = Segments.Next (PC, P.Used, H)
       and then R = Endpoints (P, (PC, H, None), Data, W, Pos),
     Post  =>
       (declare
          V : constant Verdict := From_PC (P, Data, W, PC, Pos);
        begin
          (if R.Bounds = None
           then Same (V, Miss)
           else
             Same
               (V,
                Via (P, Data, W, Resume (After, P.Used, R, H.Repeat.Lazy)))))
   is
      S : constant State := New_Path (P, PC, Pos);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if R.Bounds /= None then
         pragma Assert (E.Kind = Single and E.First.Edit = Stay);
         pragma
           Assert
             (Identical
                (Child (S, E.First),
                 (P.Peak, P.Count, E.First.Dest, others => <>)));
      end if;
   end Step_Atom;

   function Advance
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      PC    : Address;
      Pos   : Natural;
      H     : Instruction;
      After : Address) return Candidate
   is
      R : constant Progression := Endpoints (P, (PC, H, None), Data, W, Pos);
   begin
      Step_Atom (P, Data, W, PC, Pos, H, After, R);
      if R.Bounds = None then
         return (False, others => <>);
      elsif R.Bounds.Lo = R.Bounds.Hi then
         return (True, R.Bounds.Lo, True);
      end if;
      declare
         First : constant Natural :=
           (if H.Repeat.Lazy then R.Bounds.Lo else R.Bounds.Hi);
         Goal  : constant Natural :=
           (if H.Repeat.Lazy then R.Bounds.Hi else R.Bounds.Lo);
      begin
         if After = P.Used
           or else (First = Data'Length
                    and then Read (P.Code, After + 1)
                             in Opcode'Pos (End_Line) | Opcode'Pos (End_Data))
         then
            Try_First (P, Data, W, After, First, Goal);
            return (True, First, False);
         end if;
         return Preferred (P, Data, W, After, First, Goal);
      end;
   end Advance;
end Spark_Regpat.Prefixes;
