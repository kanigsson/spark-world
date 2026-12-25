with Spark_Regpat.Independent; use Spark_Regpat.Independent;
with Spark_Regpat.Failures;    use Spark_Regpat.Failures;
with Spark_Regpat.Prefixes;    use Spark_Regpat.Prefixes;
with Spark_Regpat.Codec;
with Ada.Unchecked_Deallocation;
with Spark_Regpat.Order;       use Spark_Regpat.Order;
with Spark_Regpat.Rules;       use Spark_Regpat.Rules;

package body Spark_Regpat.Search
  with SPARK_Mode
is
   use Numbers;
   type Cell;
   type List is access Cell;
   type Cell
     (Depth : Address;
      Count : Match_Count)
   is record
      Value : State (Depth, Count);
      Rest  : List;
   end record;
   procedure Free is new Ada.Unchecked_Deallocation (Cell, List);

   --  Keep the fork itself until its preferred child is exhausted. An
   --  outstanding node owes exactly its first child's result to its
   --  parent. On failure we can therefore record a fact about that fork
   --  and restore *all* state before taking the second edge.
   function Expected
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      Goal : Verdict;
      L    : access constant Cell) return Verdict
   is (if L = null or else not Forked (P, Data, W, L.Value)
       then Goal
       else Left (P, Data, W, L.Value))
   with Ghost => Static;

   function Aligned
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      Depth : Address;
      Count : Match_Count;
      Goal  : Verdict;
      L     : access constant Cell) return Boolean
   is (L = null
       or else (L.Depth = Depth
                and then L.Count = Count
                and then Forked (P, Data, W, L.Value)
                and then Same
                           (Solve (P, Data, W, L.Value),
                            Expected (P, Data, W, Goal, L.Rest))
                and then Aligned (P, Data, W, Depth, Count, Goal, L.Rest)))
   with Ghost => Static, Subprogram_Variant => (Structural => L);

   --  A successful preferred child determines its parent's result,
   --  independently of all the pending alternatives.
   procedure Win
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      Depth : Address;
      Count : Match_Count;
      Goal  : Verdict;
      L     : access constant Cell)
   with
     Ghost              => Static,
     Subprogram_Variant => (Structural => L),
     Pre                =>
       Aligned (P, Data, W, Depth, Count, Goal, L)
       and then Expected (P, Data, W, Goal, L).Found,
     Post               => Same (Expected (P, Data, W, Goal, L), Goal)
   is
   begin
      if L /= null then
         pragma Assert (Left (P, Data, W, L.Value).Found);
         pragma
           Assert
             (Same (Left (P, Data, W, L.Value), Solve (P, Data, W, L.Value)));
         Win (P, Data, W, Depth, Count, Goal, L.Rest);
      end if;
   end Win;

   --  Only the unexplored second child counts against the work left.
   function Debt
     (P : Pattern_Matcher; Data : String; W : Span; S : State)
      return Big_Positive
   is (if Forked (P, Data, W, S)
       then Work (Rank (Child (S, Expand (P, Data, W, S).Second)))
       else 1)
   with Ghost => Static;

   function Total
     (P : Pattern_Matcher; Data : String; W : Span; L : List)
      return Big_Natural
   is (if L = null
       then 0
       else Debt (P, Data, W, L.Value) + Total (P, Data, W, L.Rest))
   with Ghost => Static, Subprogram_Variant => (Structural => L);

   function Length (L : List) return Big_Natural
   is (if L = null then 0 else 1 + Length (L.Rest))
   with Ghost => Static, Subprogram_Variant => (Structural => L);

   procedure Clear (L : in out List) with Post => L = null is
   begin
      while L /= null loop
         pragma Loop_Variant (Static => (Decreases => Length (L)));
         declare
            Old : List := L;
         begin
            L := Old.Rest;
            Old.Rest := null;
            Free (Old);
         end;
      end loop;
   end Clear;

   --  A suffix may start just outside a capturing group. A frame
   --  with no repetitions left can only finish or reject. No byte
   --  is consumed by closing the group or writing the capture.
   function Suffix (S : State) return Address
   is (if S.Here.PC < S.Here.Stop
       then S.Here.PC
       elsif S.Top > 0
         and then Head (S).High = 0
         and then Head (S).Tail < Head (S).Stop
       then Head (S).Tail
       else Address'Last)
   with Inline, Pre => Ready (S);

   procedure Reject_Tail
     (P : Pattern_Matcher; Data : String; W : Span; S : State; PC : Address)
   with
     Ghost => Static,
     Pre   =>
       Valid (Data, W, S)
       and then S.Here.Kind in Chain | Group
       and then (if S.Here.Kind = Chain
                 then S.Here.PC = PC
                 else S.Here.High = 0 and then S.Here.Tail = PC)
       and then PC < S.Here.Stop
       and then Codec.Read (P.Code, PC + 1) >= 32
       and then not Literal_Hit (P, Data, W, PC, S.Here.Pos),
     Post  => Same (Solve (P, Data, W, S), Miss)
   is
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if S.Here.Kind = Chain then
         pragma Assert (E.Kind = Reject);
      elsif E.Kind /= Reject then
         pragma Assert (E.Kind = Single);
         pragma Assert (Expand (P, Data, W, Child (S, E.First)).Kind = Reject);
      end if;
   end Reject_Tail;

   procedure Reject_Suffix
     (P : Pattern_Matcher; Data : String; W : Span; S : State)
   with
     Ghost => Static,
     Pre   =>
       Valid (Data, W, S)
       and then S.Here.Kind = Chain
       and then Codec.Read (P.Code, Suffix (S) + 1) >= 32
       and then not Literal_Hit (P, Data, W, Suffix (S), S.Here.Pos),
     Post  => Same (Solve (P, Data, W, S), Miss)
   is
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if S.Here.PC < S.Here.Stop then
         Reject_Tail (P, Data, W, S, S.Here.PC);
      elsif E.Kind /= Reject then
         pragma Assert (S.Top > 0 and then Head (S).High = 0);
         pragma Assert (E.Kind = Single);
         Reject_Tail (P, Data, W, Child (S, E.First), Suffix (S));
      end if;
   end Reject_Suffix;

   --  A repeated atom has a fixed stride. If the suffix starts with a
   --  required literal, advancing one stride over a mismatch is exactly
   --  the second edge of a fork whose first child must reject.
   procedure Skip_Probe
     (P : Pattern_Matcher; Data : String; W : Span; S : State)
   with
     Ghost => Static,
     Pre   =>
       Valid (Data, W, S)
       and then S.Here.Kind = Probe
       and then Has_Next (S.Here, W)
       and then Codec.Read (P.Code, Suffix (S) + 1) >= 32
       and then not Literal_Hit (P, Data, W, Suffix (S), S.Here.Pos),
     Post  =>
       (declare
          J : constant Jump := (Retry (S.Here), Stay);
        begin
          Can_Apply (S, J)
          and then Valid (Data, W, Updated (S, J))
          and then Same
                     (Solve (P, Data, W, S),
                      Solve (P, Data, W, Updated (S, J)))
          and then Work (Rank (Updated (S, J))) < Work (Rank (S)))
   is
      E : constant Edges := Expand (P, Data, W, S);
      A : constant State := Child (S, E.First);
      B : constant State := Child (S, E.Second);
   begin
      pragma Assert (E.Kind = Fork and E.Second = (Retry (S.Here), Stay));
      pragma Assert (Suffix (A) = Suffix (S));
      Reject_Suffix (P, Data, W, A);
      pragma Assert (Same (Solve (P, Data, W, A), Miss));
      Split (Rank (S), Rank (A), Rank (B));
   end Skip_Probe;

   --  Collapse deterministic steps before dispatch. A branch without
   --  alternatives goes directly into its chain. As long as the next
   --  instruction is a matching literal there is a single successor,
   --  even in a group with suspended continuations.
   procedure Follow
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      S    : in out State;
      Dest : Point)
   with
     Inline,
     Pre  =>
       (Static =>
          Valid (Data, W, S)
          and then Expand (P, Data, W, S).Kind = Single
          and then Expand (P, Data, W, S).First = (Dest, Stay)),
     Post =>
       (Static =>
          Valid (Data, W, S)
          and then S.Here = Dest
          and then Same (Solve (P, Data, W, S), Solve (P, Data, W, S'Old))
          and then Work (Rank (S)) < Work (Rank (S'Old)))
   is
      Next : constant State := Child (S, (Dest, Stay))
      with Ghost => Static;
   begin
      Split (Rank (S), Rank (Next), Rank (Next));
      Apply (S, (Dest, Stay));
   end Follow;

   procedure Prune
     (P : Pattern_Matcher; Data : String; W : Span; S : in out State)
   with
     Inline,
     Pre  => (Static => Valid (Data, W, S)),
     Post =>
       (Static =>
          Valid (Data, W, S)
          and then Same (Solve (P, Data, W, S), Solve (P, Data, W, S'Old))
          and then Work (Rank (S)) <= Work (Rank (S'Old)))
   is
   begin
      if S.Here.Kind = Branch and then not P.Alternation then
         Follow
           (P, Data, W, S, Start (Chain, S.Here.PC, S.Here.Stop, S.Here.Pos));
      end if;

      while S.Here.Kind = Chain
        and then S.Here.PC < S.Here.Stop
        and then Codec.Read (P.Code, S.Here.PC + 1) >= 32
        and then Literal_Hit (P, Data, W, S.Here.PC, S.Here.Pos)
      loop
         pragma Loop_Variant (Increases => S.Here.PC);
         pragma Loop_Invariant (Static => Valid (Data, W, S));
         pragma
           Loop_Invariant
             (Static =>
                Same
                  (Solve (P, Data, W, S), Solve (P, Data, W, S'Loop_Entry)));
         pragma
           Loop_Invariant
             (Static => Work (Rank (S)) <= Work (Rank (S'Loop_Entry)));
         Follow
           (P,
            Data,
            W,
            S,
            Start (Chain, S.Here.PC + 1, S.Here.Stop, S.Here.Pos + 1));
      end loop;

      if S.Here.Kind = Probe and then Codec.Read (P.Code, Suffix (S) + 1) >= 32
      then
         while Has_Next (S.Here, W)
           and then not Literal_Hit (P, Data, W, Suffix (S), S.Here.Pos)
         loop
            pragma Loop_Variant (Decreases => abs (S.Here.Pos - S.Here.Goal));
            pragma Loop_Invariant (Static => Valid (Data, W, S));
            pragma
              Loop_Invariant
                (S.Here.Kind = Probe
                   and S.Here.PC = S.Here'Loop_Entry.PC
                   and S.Here.Stop = S.Here'Loop_Entry.Stop);
            pragma
              Loop_Invariant (Static => Suffix (S) = Suffix (S'Loop_Entry));
            pragma
              Loop_Invariant
                (Static =>
                   Same
                     (Solve (P, Data, W, S),
                      Solve (P, Data, W, S'Loop_Entry)));
            pragma
              Loop_Invariant
                (Static => Work (Rank (S)) <= Work (Rank (S'Loop_Entry)));
            Skip_Probe (P, Data, W, S);
            declare
               Next : constant State := Updated (S, (Retry (S.Here), Stay))
               with Ghost => Static;
            begin
               S.Here.Pos := Retry (S.Here).Pos;
               Lemma_Same (S, Next);
            end;
         end loop;
      end if;
   end Prune;

   --  If the first child cannot match a required leading byte,
   --  prefer the other child without creating a choice point.
   function Blocked
     (P : Pattern_Matcher; Data : String; W : Span; T : Point) return Boolean
   is (T.Kind in Chain | Branch
       and then T.PC < T.Stop
       and then (T.Kind = Chain or else not P.Alternation)
       and then Codec.Read (P.Code, T.PC + 1) >= 32
       and then not Literal_Hit (P, Data, W, T.PC, T.Pos))
   with Inline, Pre => Within (Data, W, T.Pos);

   procedure Reject_Blocked
     (P : Pattern_Matcher; Data : String; W : Span; S : State)
   with
     Ghost => Static,
     Pre   => Valid (Data, W, S) and then Blocked (P, Data, W, S.Here),
     Post  => Same (Solve (P, Data, W, S), Miss)
   is
      T : constant Point := S.Here;
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if T.Kind = Chain then
         pragma Assert (E.Kind = Reject);
      else
         pragma Assert (E.Kind = Single);
         pragma Assert (Expand (P, Data, W, Child (S, E.First)).Kind = Reject);
      end if;
   end Reject_Blocked;

   procedure Exhaust
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      S     : in out State;
      Found : out Boolean)
   with Pre => Ready (S) and Within (Data, W, S.Here.Pos), Post => Ready (S);
   pragma
     Postcondition
       (Static =>
          Same
            (Solve (P, Data, W, S'Old),
             (if Found then Success (S) else Miss)));

   procedure Exhaust
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      S     : in out State;
      Found : out Boolean)
   is
      Goal        : constant Verdict := Solve (P, Data, W, S)
      with Ghost => Static;
      L           : List := null;
      Cached      : Boolean := False;
      Depth       : constant Address := S.Depth;
      Count       : constant Match_Count := S.Count;
      Saved       : State (Depth, Count);
      History     : Cache;
      --  Only check the program for references after evidence of
      --  heavy backtracking. The history itself takes constant space.
      Delay_Count : Natural range 0 .. 32 := 32;
   begin
      loop
         pragma Loop_Invariant (Static => Valid (Data, W, S));
         pragma
           Loop_Invariant (S.Depth = Saved.Depth and S.Count = Saved.Count);
         pragma Loop_Invariant (Static => Sound (P, Data, W, History));
         pragma
           Loop_Invariant
             (Static => Aligned (P, Data, W, S.Depth, S.Count, Goal, L));
         pragma
           Loop_Invariant
             (Static =>
                (if Cached
                 then
                   Forked (P, Data, W, Saved)
                   and then Same
                              (Solve (P, Data, W, Saved),
                               Expected (P, Data, W, Goal, L))
                   and then Same
                              (Solve (P, Data, W, S), Left (P, Data, W, Saved))
                 else L = null and then Same (Solve (P, Data, W, S), Goal)));
         pragma
           Loop_Variant
             (Static =>
                (Decreases =>
                   Work (Rank (S))
                   + (if Cached then Debt (P, Data, W, Saved) else 0)
                   + Total (P, Data, W, L)));
         Prune (P, Data, W, S);
         declare
            E : constant Edges := Expand (P, Data, W, S);
         begin
            case E.Kind is
               when Hit    =>
                  Found := True;
                  if Cached then
                     pragma
                       Assert
                         (Static =>
                            Same (Solve (P, Data, W, Saved), Success (S)));
                     Win (P, Data, W, Depth, Count, Goal, L);
                  end if;
                  pragma Assert (Static => Same (Goal, Success (S)));
                  Clear (L);
                  pragma Assert (L = null);
                  return;

               when Reject =>
                  if not Cached then
                     Found := False;
                     pragma Assert (Static => Same (Goal, Miss));
                     return;
                  end if;
                  pragma Assert (Static => Failed (P, Data, W, Saved));
                  if Delay_Count /= 0 then
                     Delay_Count := Delay_Count - 1;
                  elsif Saved.Here.Kind = Group then
                     Remember (P, Data, W, History, Saved);
                  end if;
                  declare
                     Pair : constant Edges := Expand (P, Data, W, Saved);
                  begin
                     S := Saved;
                     Apply (S, Pair.Second);
                     pragma
                       Assert
                         (Static =>
                            Same
                              (Solve (P, Data, W, S),
                               Expected (P, Data, W, Goal, L)));
                  end;
                  if L = null then
                     Cached := False;
                  else
                     declare
                        Old : List := L;
                     begin
                        Saved := Old.Value;
                        L := Old.Rest;
                        Old.Rest := null;
                        Free (Old);
                     end;
                  end if;

               when Single =>
                  declare
                     A : constant State := Child (S, E.First)
                     with Ghost => Static;
                  begin
                     Split (Rank (S), Rank (A), Rank (A));
                     Apply (S, E.First);
                  end;

               when Fork   =>
                  declare
                     A : constant State := Child (S, E.First)
                     with Ghost => Static;
                     B : constant State := Child (S, E.Second)
                     with Ghost => Static;
                  begin
                     Split (Rank (S), Rank (A), Rank (B));
                     if Blocked (P, Data, W, E.First.Dest) then
                        Reject_Blocked (P, Data, W, A);
                        Apply (S, E.Second);
                     elsif Known (W, History, S) then
                        Justify (P, Data, W, History, S);
                        Apply (S, E.Second);
                     else
                        if Cached then
                           L := new Cell'(S.Depth, S.Count, Saved, L);
                        end if;
                        Cached := True;
                        Saved := S;
                        Apply (S, E.First);
                     end if;
                  end;
            end case;
         end;
      end loop;
   end Exhaust;
   --  Keep storage for the full backtracking loop off the preferred path.
   pragma No_Inline (Exhaust);

   --  Try the preferred path with a single checkpoint. Only if this
   --  fails do we replay from the first unresolved choice.
   procedure Execute
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      S     : in out State;
      Found : out Boolean)
   is
      Goal   : constant Verdict := Solve (P, Data, W, S)
      with Ghost => Static;
      Cached : Boolean := False;
      Depth  : constant Address := S.Depth;
      Count  : constant Match_Count := S.Count;
      Saved  : State (Depth, Count);
   begin
      loop
         pragma Loop_Invariant (Static => Valid (Data, W, S));
         pragma
           Loop_Invariant (S.Depth = Saved.Depth and S.Count = Saved.Count);
         pragma
           Loop_Invariant
             (Static =>
                (if Cached
                 then
                   Valid (Data, W, Saved)
                   and then Same (Goal, Solve (P, Data, W, Saved))
                   and then (if Solve (P, Data, W, S).Found
                             then Same (Goal, Solve (P, Data, W, S)))
                 else Same (Goal, Solve (P, Data, W, S))));
         pragma Loop_Variant (Static => (Decreases => Work (Rank (S))));
         Prune (P, Data, W, S);
         declare
            E : constant Edges := Expand (P, Data, W, S);
         begin
            case E.Kind is
               when Hit           =>
                  Found := True;
                  return;

               when Reject        =>
                  if Cached then
                     S := Saved;
                     Exhaust (P, Data, W, S, Found);
                  else
                     Found := False;
                  end if;
                  return;

               when Single | Fork =>
                  declare
                     A : constant State := Child (S, E.First)
                     with Ghost => Static;
                  begin
                     Split (Rank (S), Rank (A), Rank (A));
                     if E.Kind = Fork
                       and then Blocked (P, Data, W, E.First.Dest)
                     then
                        Reject_Blocked (P, Data, W, A);
                        declare
                           B : constant State := Child (S, E.Second)
                           with Ghost => Static;
                        begin
                           Split (Rank (S), Rank (A), Rank (B));
                           Apply (S, E.Second);
                        end;
                     else
                        if E.Kind = Fork and then not Cached then
                           Cached := True;
                           Saved := S;
                        end if;
                        Apply (S, E.First);
                     end if;
                  end;
            end case;
         end;
      end loop;
   end Execute;
end Spark_Regpat.Search;
