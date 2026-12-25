with Spark_Regpat.Codec;    use Spark_Regpat.Codec;
with Spark_Regpat.Order;    use Spark_Regpat.Order;
with Spark_Regpat.Segments; use Spark_Regpat.Segments;

package body Spark_Regpat.Guards
  with SPARK_Mode
is
   use Spark_Regpat.Rules;
   use type Pattern_Bytes.Byte_Set;
   --  This only bounds the amount of speculative analysis. Beyond it
   --  the matcher tries all starting positions.
   Lookahead : constant := 8;

   function Initials
     (P : Pattern_Matcher; PC, Stop : Address; Fuel : Natural)
      return Pattern_Bytes.Byte_Set
   is (if Fuel = 0 or PC >= Stop
       then Pattern_Bytes.Full
       else
         (declare
            H : constant Instruction := Decode (P.Code, PC);
            K : constant Address := Cut (P, PC, Stop);
          begin
            (if K = PC or H.Op /= Literal or H.Repeat.Low = 0
             then Pattern_Bytes.Full
             else
               Pattern_Bytes.Single (H.Arg, Caseless (P.Flags))
               or (if K = Stop
                   then Pattern_Bytes.Empty
                   else Initials (P, K + 1, Stop, Fuel - 1)))))
   with Subprogram_Variant => (Decreases => Fuel);

   function Inspect
     (P        : Pattern_Matcher;
      PC, Stop : Address;
      K        : Form;
      Depth    : Natural := Look_Through) return Filter
   is (if PC >= Stop
       then (others => <>)
       elsif K = Branch and then Cut (P, PC, Stop) /= Stop
       then
         (declare
            Set : constant Pattern_Bytes.Byte_Set :=
              Initials (P, PC, Stop, Lookahead);
          begin
            (if Set = Pattern_Bytes.Full
             then (others => <>)
             else (Mode => Letters, Set => Set)))
       else
         (declare
            H : constant Instruction := Decode (P.Code, PC);
          begin
            (if Ordinary (H) and H.Repeat.Low > 0
             then (Mode => Required, PC => PC, H => H)
             elsif H.Op = Open and Depth > 0
             then
               (declare
                  Inside : constant Address := Next (PC, Stop, H);
                  End_PC : constant Address :=
                    Find (P.Code, Inside, Stop, Closing);
                begin
                  (if End_PC = Stop
                     or else Decode (P.Code, End_PC).Repeat.Low = 0
                   then (others => <>)
                   else Inspect (P, Inside, End_PC, Branch, Depth - 1)))
             else (others => <>))));

   --  Straight already determined whether the root has a choice.
   --  Reuse that fact, including when a group contains its own bars.
   function Leading (P : Pattern_Matcher; One_Branch : Boolean) return Filter
   is
   begin
      if not One_Branch then
         return Prepare (P);
      elsif P.Used = 0 then
         return (others => <>);
      elsif Read (P.Code, 1) >= 32 then
         return
           (Mode   => Required,
            H      => (Literal, Character'Val (Read (P.Code, 1)), Once),
            others => <>);
      elsif Read (P.Code, 1) in Assertion_Tag then
         return
           (Mode   => Required,
            H      => (Opcode'Val (Read (P.Code, 1)), ASCII.NUL, Once),
            others => <>);
      else
         return Inspect (P, 0, P.Used, Chain);
      end if;
   end Leading;

   function Excludes
     (B : Pattern_Bytes.Byte_Set; Data : String; W : Span; Pos : Natural)
      return Boolean
   is (B /= Pattern_Bytes.Full
       and then (Pos = W.Hi
                 or else not Pattern_Bytes.Contains
                               (B, Pattern_Bytes.Byte (Data, Pos))))
   with Ghost => Static, Pre => Within (Data, W, Pos);

   procedure Reject_Alternatives
     (P : Pattern_Matcher; Data : String; W : Span; S : State; Fuel : Natural)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Fuel),
     Pre                =>
       Valid (Data, W, S)
       and then S.Here.Kind = Branch
       and then Excludes
                  (Initials (P, S.Here.PC, S.Here.Stop, Fuel),
                   Data,
                   W,
                   S.Here.Pos),
     Post               => Same (Solve (P, Data, W, S), Miss)
   is
      T     : constant Point := S.Here;
      E     : constant Edges := Expand (P, Data, W, S);
      H     : constant Instruction := Decode (P.Code, T.PC);
      K     : constant Address := Cut (P, T.PC, T.Stop);
      First : constant State := Child (S, E.First);
   begin
      pragma
        Assert (Fuel > 0 and T.PC < K and H.Op = Literal and H.Repeat.Low > 0);
      pragma Assert (not Accepts (P, (T.PC, H, None), Data, W, T.Pos));
      pragma Assert (Expand (P, Data, W, First).Kind = Rules.Reject);
      pragma Assert (Same (Solve (P, Data, W, First), Miss));
      if K /= T.Stop then
         pragma
           Assert
             (Excludes
                (Initials (P, K + 1, T.Stop, Fuel - 1), Data, W, T.Pos));
         Reject_Alternatives (P, Data, W, Child (S, E.Second), Fuel - 1);
      end if;
   end Reject_Alternatives;

   procedure Reject_At
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      S     : State;
      Depth : Natural := Look_Through)
   is
      T : constant Point := S.Here;
      H : constant Instruction := Decode (P.Code, T.PC);
   begin
      if T.Kind = Branch and then Cut (P, T.PC, T.Stop) /= T.Stop then
         Reject_Alternatives (P, Data, W, S, Lookahead);
         return;
      end if;
      declare
         E    : constant Edges := Expand (P, Data, W, S);
         C    : constant State :=
           (if T.Kind = Branch then Child (S, E.First) else S);
         Link : constant Edges := Expand (P, Data, W, C);
      begin
         pragma Assert (T.PC < T.Stop);
         pragma
           Assert
             (C.Here.Kind = Chain
                and C.Here.PC = T.PC
                and C.Here.Stop = T.Stop
                and C.Here.Pos = T.Pos);
         if H.Op = Open then
            pragma Assert (Depth > 0 and Link.Kind = Single);
            declare
               G     : constant State := Child (C, Link.First);
               Enter : constant Edges := Expand (P, Data, W, G);
            begin
               pragma Assert (G.Here.Kind = Group and G.Here.Low > 0);
               if Enter.Kind /= Rules.Reject then
                  Reject_At (P, Data, W, Child (G, Enter.First), Depth - 1);
               end if;
               pragma Assert (Same (Solve (P, Data, W, G), Miss));
            end;
         else
            pragma Assert (Link.Kind = Rules.Reject);
         end if;
         pragma Assert (Same (Solve (P, Data, W, C), Miss));
      end;
   end Reject_At;
end Spark_Regpat.Guards;
