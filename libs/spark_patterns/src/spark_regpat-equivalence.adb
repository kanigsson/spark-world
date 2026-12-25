with Regpat_Syntax;          use Regpat_Syntax;
with Spark_Regpat.Codec;     use Spark_Regpat.Codec;
with Spark_Regpat.Segments;  use Spark_Regpat.Segments;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Rules;     use Spark_Regpat.Rules;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;
with Spark_Regpat.Order;     use Spark_Regpat.Order;

package body Spark_Regpat.Equivalence
  with SPARK_Mode
is
   use Selection;

   procedure Same_Delimiter
     (L, R : Tape; PC, Stop, Depth : Address; Mode : Target)
   with
     Pre                =>
       Same_Bytes (L, R) and then PC <= Stop and then Depth <= PC,
     Post               =>
       Delimiter (L, PC, Stop, Depth, Mode)
       = Delimiter (R, PC, Stop, Depth, Mode),
     Subprogram_Variant => (Decreases => Stop - PC)
   is
   begin
      if PC < Stop then
         declare
            H : constant Instruction := Decode (L, PC);
         begin
            Lemma_Decode (L, R, PC);
            if not Delimits (H.Op, Depth, Mode) then
               Same_Delimiter
                 (L, R, Next (PC, Stop, H), Stop, Nesting (H.Op, Depth), Mode);
            end if;
         end;
      end if;
   end Same_Delimiter;

   procedure Same_Chain
     (L, R : Pattern_Matcher; Data : String; W : Span; S : State; E : Edges)
   with
     Pre  =>
       Compiler.Equivalent (L, R)
       and then Valid (Data, W, S)
       and then S.Here.Kind = Chain
       and then Chain_Rule (L, Data, W, S, E),
     Post => Chain_Rule (R, Data, W, S, E)
   is
      T : constant Point := S.Here;
      H : constant Instruction := Decode (L.Code, T.PC);
   begin
      Lemma_Decode (L.Code, R.Code, T.PC);
      if T.PC >= T.Stop then
         pragma Assert (Finish_Rule (W, S, E));
      elsif H.Op = Open then
         declare
            I : constant Address := Next (T.PC, T.Stop, H);
            K : constant Address := Find (L.Code, I, T.Stop, Closing);
         begin
            Same_Delimiter (L.Code, R.Code, I, T.Stop, 0, Closing);
            pragma Assert (K = Find (R.Code, I, T.Stop, Closing));
            Lemma_Decode (L.Code, R.Code, K);
            pragma Assert (Open_Rule (R, W, T, I, E));
         end;
      elsif H.Op = Reference then
         Same_Endpoints
           (L, R, (T.PC, H, Saved (S, Character'Pos (H.Arg))), Data, W, T.Pos);
      elsif Ordinary (H) then
         Same_Endpoints (L, R, (T.PC, H, None), Data, W, T.Pos);
         pragma Assert (Atomic_Rule (R, Data, W, T, H, None, E));
      end if;
   end Same_Chain;

   --  A node obtained from L satisfies the rules for R. In particular
   --  the bodies of groups and both alternatives have the same bounds.
   procedure Transfer
     (L, R : Pattern_Matcher; Data : String; W : Span; S : State; E : Edges)
   with
     Pre  =>
       Compiler.Equivalent (L, R)
       and then Valid (Data, W, S)
       and then Follows (L, Data, W, S, E),
     Post => Follows (R, Data, W, S, E)
   is
      T : constant Point := S.Here;
   begin
      case T.Kind is
         when Group | Probe =>
            null;

         when Chain         =>
            Same_Chain (L, R, Data, W, S, E);

         when Branch        =>
            if T.PC < T.Stop then
               Same_Delimiter (L.Code, R.Code, T.PC, T.Stop, 0, Alternative);
            end if;
            pragma Assert (Cut (L, T.PC, T.Stop) = Cut (R, T.PC, T.Stop));
      end case;
   end Transfer;

   procedure Tree (L, R : Pattern_Matcher; Data : String; W : Span; S : State)
   with
     Pre                =>
       Compiler.Equivalent (L, R) and then Valid (Data, W, S),
     Post               => Same (Solve (L, Data, W, S), Solve (R, Data, W, S)),
     Subprogram_Variant => (Decreases => Rank (S))
   is
      E : constant Edges := Expand (L, Data, W, S);
   begin
      Transfer (L, R, Data, W, S, E);
      Lemma_Node (R, Data, W, S, E);
      if E.Kind in Single | Fork then
         Tree (L, R, Data, W, Child (S, E.First));
         if E.Kind = Fork then
            Tree (L, R, Data, W, Child (S, E.Second));
         end if;
      end if;
   end Tree;

   procedure Lemma_Answer
     (L, R       : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive)
   is
      W : constant Span := Window (Data, Data_First, Data_Last);
   begin
      for I in reverse W.Lo .. Last_Start (Data, W) loop
         Lemma_Same (Initial (L, I), Initial (R, I));
         Tree (L, R, Data, W, Initial (L, I));
         pragma
           Loop_Invariant
             (Try_From (L, Data, W, I) = Try_From (R, Data, W, I));
      end loop;
   end Lemma_Answer;
end Spark_Regpat.Equivalence;
