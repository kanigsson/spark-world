package body Spark_Regpat.Rules
  with SPARK_Mode
is
   Failure : constant Edges := (Reject, others => <>);
   Success : constant Edges := (Hit, others => <>);

   function Go (T : Point; Edit : Operation := Stay) return Edges
   is ((Single, (T, Edit), others => <>))
   with Inline;
   function Choose (A, B : Point) return Edges
   is ((Fork, (A, Stay), (B, Stay)))
   with Inline;

   --  A top-level bar only. The right branch will split again if
   --  necessary. Its input position is exactly that of the left branch.
   function Alternatives
     (P : Pattern_Matcher; W : Span; S : State) return Edges
   with
     Pre  => Ready (S) and S.Here.Kind = Branch and S.Here.Pos in W.Lo .. W.Hi,
     Post =>
       (Static =>
          Legal (S, W, Alternatives'Result)
          and then Branch_Rule (P, S, Alternatives'Result))
   is
      T    : Point renames S.Here;
      K    : constant Address := Cut (P, T.PC, T.Stop);
      Left : constant Point := Start (Chain, T.PC, K, T.Pos);
   begin
      if K = T.Stop then
         return Go (Left);
      else
         return Choose (Left, Start (Branch, K + 1, T.Stop, T.Pos));
      end if;
   end Alternatives;

   --  After a group returns, the saved starting offset and the current
   --  offset delimit its capture. Stop an empty iteration as soon as
   --  the required number of iterations has been reached.
   function Finish (W : Span; S : State) return Edges
   with
     Pre  => Ready (S) and S.Here.Pos in W.Lo .. W.Hi,
     Post =>
       (Static =>
          Legal (S, W, Finish'Result)
          and then Finish_Rule (W, S, Finish'Result))
   is
   begin
      if S.Top = 0 then
         return Success;
      end if;
      declare
         G : constant Point := Head (S);
      begin
         if G.Kind /= Group or else G.Tail not in G.PC .. G.Stop then
            return Failure;
         elsif G.Pos = S.Here.Pos and G.Low = 0 then
            return Go (Start (Chain, G.Tail, G.Stop, S.Here.Pos), Pop);
         else
            return Go (Resume_Group (G, S.Here.Pos, W.Hi), Pop);
         end if;
      end;
   end Finish;

   function Begin_Group
     (P      : Pattern_Matcher;
      W      : Span;
      S      : State;
      Inside : Address;
      Slot   : Match_Count) return Edges
   with
     Pre  =>
       Ready (S)
       and S.Here.Pos in W.Lo .. W.Hi
       and S.Here.PC < Inside
       and Inside <= S.Here.Stop,

     Post =>
       (Static =>
          Legal (S, W, Begin_Group'Result)
          and then Open_Rule (P, W, S.Here, Inside, Begin_Group'Result));
   pragma
     Precondition
       (Static => Slot = Character'Pos (Codec.Decode (P.Code, S.Here.PC).Arg));
   function Begin_Group
     (P      : Pattern_Matcher;
      W      : Span;
      S      : State;
      Inside : Address;
      Slot   : Match_Count) return Edges
   is
      T   : Point renames S.Here;
      Cut : constant Address := Find (P.Code, Inside, T.Stop, Closing);
   begin
      if Cut = T.Stop then
         return Failure;
      end if;
      declare
         H    : constant Instruction := Codec.Decode (P.Code, Cut);
         --  Each nonempty iteration consumes at least one byte. There
         --  can also be Low required empty iterations and one final
         --  optional empty iteration.
         High : constant Budget :=
           (if H.Repeat.High = Unlimited
            then Wide (W.Hi - T.Pos) + Wide (H.Repeat.Low) + 1
            else Wide (H.Repeat.High));
      begin
         return
           Go
             ((Kind    => Group,
               PC      => Inside,
               Stop    => T.Stop,
               Pos     => T.Pos,
               Closing => Cut,
               Tail    => Next (Cut, T.Stop, H),
               Slot    => Slot,
               Low     => H.Repeat.Low,
               High    => High,
               Lazy    => H.Repeat.Lazy,
               others  => <>));
      end;
   end Begin_Group;

   function Enter_Or_Exit (W : Span; S : State) return Edges
   with
     Pre  => Ready (S) and S.Here.Kind = Group and S.Here.Pos in W.Lo .. W.Hi,
     Post =>
       (Static =>
          Legal (S, W, Enter_Or_Exit'Result)
          and then Group_Rule (S, Enter_Or_Exit'Result))
   is
      G     : Point renames S.Here;
      Enter : constant Jump := (Start (Branch, G.PC, G.Closing, G.Pos), Push);
      Leave : constant Jump := (Start (Chain, G.Tail, G.Stop, G.Pos), Stay);
   begin
      if G.Closing not in G.PC .. G.Stop
        or else G.Tail not in G.Closing .. G.Stop
        or else Wide (G.Low) > G.High
      then
         return Failure;
      elsif G.High = 0 then
         return Go (Leave.Dest);
      elsif S.Top = S.Depth then
         --  Defensive for malformed code. A legal source reserves its
         --  maximum group nesting, irrespective of the repeat counts.
         return Failure;
      elsif G.Low > 0 then
         return Go (Enter.Dest, Push);
      elsif G.Lazy then
         return (Fork, Leave, Enter);
      else
         return (Fork, Enter, Leave);
      end if;
   end Enter_Or_Exit;

   function Concatenate
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Edges
   with
     Pre  =>
       Ready (S) and S.Here.Kind = Chain and Within (Data, W, S.Here.Pos),
     Post =>
       (Static =>
          Legal (S, W, Concatenate'Result)
          and then Chain_Rule (P, Data, W, S, Concatenate'Result))
   is
      T : Point renames S.Here;
   begin
      if T.PC >= T.Stop then
         return Finish (W, S);
      end if;
      declare
         H       : constant Instruction := Codec.Decode (P.Code, T.PC);
         After   : constant Address := Next (T.PC, T.Stop, H);
         Slot    : constant Match_Count := Character'Pos (H.Arg);
         Backref : constant Span :=
           (if H.Op = Reference then Saved (S, Slot) else None);
         A       : constant Atom := (T.PC, H, Backref);
      begin
         if H.Op = Open then
            return Begin_Group (P, W, S, After, Slot);
         elsif H.Op in Bar | Close then
            return Failure;
         end if;
         declare
            R : constant Progression := Endpoints (P, A, Data, W, T.Pos);
         begin
            if R.Bounds = None then
               return Failure;
            end if;
            return Go (Resume (After, T.Stop, R, H.Repeat.Lazy));
         end;
      end;
   end Concatenate;

   function Try_Endpoint (W : Span; S : State) return Edges
   with
     Pre  => Ready (S) and S.Here.Kind = Probe and S.Here.Pos in W.Lo .. W.Hi,
     Post =>
       (Static =>
          Legal (S, W, Try_Endpoint'Result)
          and then Probe_Rule (S.Here, W, Try_Endpoint'Result))
   is
      T    : Point renames S.Here;
      Test : constant Point := Start (Chain, T.PC, T.Stop, T.Pos);
   begin
      return (if Has_Next (T, W) then Choose (Test, Retry (T)) else Go (Test));
   end Try_Endpoint;

   function Expand
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Edges
   is (case S.Here.Kind is
         when Branch => Alternatives (P, W, S),
         when Chain  => Concatenate (P, Data, W, S),
         when Group  => Enter_Or_Exit (W, S),
         when Probe  => Try_Endpoint (W, S));
end Spark_Regpat.Rules;
