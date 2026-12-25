with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Order;     use Spark_Regpat.Order;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;
with Pattern_Bytes;          use Pattern_Bytes;
with Regpat_Syntax;          use Regpat_Syntax;
with Spark_Regpat.Segments;  use Spark_Regpat.Segments;
with Spark_Regpat.Codec;     use Spark_Regpat.Codec;

package body Spark_Regpat.Requirements
  with SPARK_Mode
is
   use Spark_Regpat.Rules;
   Absent : constant Address := Address'Last;
   --  A single required byte just before a strict end assertion has
   --  only one possible location. A multiline $ is deliberately excluded.
   function Final_Byte (P : Pattern_Matcher; Target : Address) return Boolean
   is (declare
         H     : constant Instruction := Decode (P.Code, Target);
         After : constant Natural := Target + Cost (H);
       begin
         (H.Repeat = Once
          and then After < P.Used
          and then (declare
                      A : constant Instruction := Decode (P.Code, After);
                    begin
                      A.Repeat.Low > 0
                      and then (A.Op = End_Data
                                or else (A.Op = End_Line
                                         and then (P.Flags and Multiple_Lines)
                                                  = 0)))))
   with Inline;

   --  The instruction at Target occurs on every successful path through
   --  this chain. For a group we may depend on its tail, or on its body
   --  when a copy is compulsory and no other branch bypasses that copy.
   function Needs
     (P : Pattern_Matcher; Target, PC, Stop : Address) return Boolean
   is (if PC >= Stop
       then False
       else
         (declare
            H     : constant Instruction := Decode (P.Code, PC);
            After : constant Address := Next (PC, Stop, H);
          begin
            (if PC = Target
             then
               H.Op in Literal | Class
               and then H.Repeat.Low > 0
               and then (if Final_Byte (P, Target) then After < Stop)
             elsif H.Op = Open
             then
               (declare
                  K      : constant Address :=
                    Find (P.Code, After, Stop, Closing);
                  Ending : constant Instruction := Decode (P.Code, K);
                begin
                  K < Stop
                  and then ((Ending.Repeat.Low > 0
                             and then Cut (P, After, K) = K
                             and then Needs (P, Target, After, K))
                            or else Needs
                                      (P,
                                       Target,
                                       Next (K, Stop, Ending),
                                       Stop)))
             else Needs (P, Target, After, Stop))))
   with
     Ghost              => Static,
     Subprogram_Variant => (Increases => PC),
     Post               => (if Needs'Result then Target in PC .. Stop - 1);

   function Required_Here
     (P : Pattern_Matcher; Target : Address; Q : Point) return Boolean
   is (case Q.Kind is
         when Group         =>
           Needs (P, Target, Q.Tail, Q.Stop)
           or else (Q.Low > 0
                    and then Cut (P, Q.PC, Q.Closing) = Q.Closing
                    and then Needs (P, Target, Q.PC, Q.Closing)),
         when Branch        =>
           Cut (P, Q.PC, Q.Stop) = Q.Stop
           and then Needs (P, Target, Q.PC, Q.Stop),
         when Chain | Probe => Needs (P, Target, Q.PC, Q.Stop))
   with Ghost => Static;

   function Deferred
     (P : Pattern_Matcher; Target : Address; Q : Point) return Boolean
   is (Q.Kind = Group and then Needs (P, Target, Q.Tail, Q.Stop))
   with Ghost => Static;

   function Required_In
     (P : Pattern_Matcher; Target : Address; S : State) return Boolean
   is (Required_Here (P, Target, S.Here)
       or else (for some I in 1 .. S.Top =>
                  Deferred (P, Target, S.Frames (I))))
   with Ghost => Static, Pre => Ready (S);

   function Missing
     (P      : Pattern_Matcher;
      Target : Address;
      Data   : String;
      W      : Span;
      Base   : Natural) return Boolean
   is (for all I in Natural'Max (W.Lo, Base) .. W.Hi =>
         not Accepts (P, (Target, Decode (P.Code, Target), None), Data, W, I)
         or else (I /= Data'Length - 1 and then Final_Byte (P, Target)))
   with Ghost => Static, Pre => W.Hi <= Data'Length;

   --  Preserve the requirement on both edges. A push suspends its
   --  tail in a frame. A pop makes that tail active again.
   procedure Carry
     (P      : Pattern_Matcher;
      Target : Address;
      Data   : String;
      W      : Span;
      S      : State;
      J      : Jump)
   with
     Ghost => Static,
     Pre   =>
       Valid (Data, W, S)
       and then Required_In (P, Target, S)
       and then Missing (P, Target, Data, W, Floor (S.Here))
       and then not (S.Here.Kind = Chain
                     and S.Here.PC = Target
                     and Required_Here (P, Target, S.Here))
       and then Progress (S, J)
       and then (declare
                   E : constant Edges := Expand (P, Data, W, S);
                 begin
                   (E.Kind in Single | Fork and then J = E.First)
                   or else (E.Kind = Fork and then J = E.Second)),
     Post  => Required_In (P, Target, Child (S, J))
   is
      T : constant Point := S.Here;
      R : constant State := Child (S, J);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if not Required_Here (P, Target, T) then
         for I in 1 .. S.Top loop
            pragma
              Loop_Invariant
                (for all K in 1 .. I - 1 =>
                   not Deferred (P, Target, S.Frames (K)));
            if Deferred (P, Target, S.Frames (I)) then
               if I <= R.Top then
                  pragma Assert (R.Frames (I) = S.Frames (I));
                  pragma Assert (Deferred (P, Target, R.Frames (I)));
               else
                  pragma
                    Assert (I = S.Top and J.Edit = Pop and T.Kind = Chain);
                  pragma Assert (T.PC >= T.Stop and Finish_Rule (W, S, E));
                  pragma Assert (Required_Here (P, Target, R.Here));
               end if;
               return;
            end if;
         end loop;
         pragma Assert (False);
      end if;
      case T.Kind is
         when Group          =>
            if J.Edit = Push and then Needs (P, Target, T.Tail, T.Stop) then
               pragma Assert (Deferred (P, Target, R.Frames (R.Top)));
            else
               pragma Assert (Required_Here (P, Target, R.Here));
            end if;

         when Chain          =>
            pragma Assert (T.PC < T.Stop);
            declare
               H     : constant Instruction := Decode (P.Code, T.PC);
               After : constant Address := Next (T.PC, T.Stop, H);
            begin
               if T.PC = Target then
                  pragma Assert (H.Op in Literal | Class and H.Repeat.Low > 0);
                  pragma
                    Assert
                      (not Accepts (P, (Target, H, None), Data, W, T.Pos));
                  pragma Assert (E.Kind = Reject);
               elsif H.Op = Open then
                  pragma Assert (Open_Rule (P, W, T, After, E));
                  pragma Assert (Required_Here (P, Target, R.Here));
               else
                  pragma
                    Assert
                      (R.Here.Kind in Chain | Probe
                         and R.Here.PC = After
                         and R.Here.Stop = T.Stop);
                  pragma Assert (Needs (P, Target, After, T.Stop));
               end if;
            end;

         when Branch | Probe =>
            pragma Assert (Required_Here (P, Target, R.Here));
      end case;
   end Carry;

   --  Either the required atom rejects here, or it would leave
   --  the following end assertion at the wrong position.
   procedure At_Target
     (P : Pattern_Matcher; Data : String; W : Span; S : State)
   with
     Ghost => Static,
     Pre   =>
       Valid (Data, W, S)
       and then S.Here.Kind = Chain
       and then Required_Here (P, S.Here.PC, S.Here)
       and then Missing (P, S.Here.PC, Data, W, S.Here.Pos),
     Post  => Same (Solve (P, Data, W, S), Miss)
   is
      T : constant Point := S.Here;
      H : constant Instruction := Decode (P.Code, T.PC);
      E : constant Edges := Expand (P, Data, W, S);
   begin
      pragma Assert (H.Op in Literal | Class and H.Repeat.Low > 0);
      if Accepts (P, (T.PC, H, None), Data, W, T.Pos) then
         pragma Assert (Final_Byte (P, T.PC) and T.Pos /= Data'Length - 1);
         pragma Assert (E.Kind = Single and E.First.Dest.Pos = T.Pos + 1);
         declare
            C : constant State := Child (S, E.First);
            A : constant Instruction := Decode (P.Code, C.Here.PC);
         begin
            pragma Assert (C.Here.PC = T.PC + Cost (H) and C.Here.PC < T.Stop);
            pragma Assert (A.Repeat.Low > 0 and A.Op in End_Line | End_Data);
            pragma
              Assert
                (not Accepts (P, (C.Here.PC, A, None), Data, W, C.Here.Pos));
            pragma Assert (Expand (P, Data, W, C).Kind = Reject);
            pragma Assert (Same (Solve (P, Data, W, C), Miss));
         end;
      else
         pragma Assert (E.Kind = Reject);
      end if;
   end At_Target;

   procedure Exclude
     (P      : Pattern_Matcher;
      Target : Address;
      Data   : String;
      W      : Span;
      S      : State)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Rank (S)),
     Pre                =>
       Valid (Data, W, S)
       and then Required_In (P, Target, S)
       and then Missing (P, Target, Data, W, Floor (S.Here)),
     Post               => Same (Solve (P, Data, W, S), Miss)
   is
      E : constant Edges := Expand (P, Data, W, S);
   begin
      pragma Assert (E.Kind /= Hit);
      if S.Here.Kind = Chain
        and S.Here.PC = Target
        and Required_Here (P, Target, S.Here)
      then
         At_Target (P, Data, W, S);
      elsif E.Kind in Single | Fork then
         Carry (P, Target, Data, W, S, E.First);
         Exclude (P, Target, Data, W, Child (S, E.First));
         if E.Kind = Fork then
            Carry (P, Target, Data, W, S, E.Second);
            Exclude (P, Target, Data, W, Child (S, E.Second));
         end if;
      end if;
   end Exclude;

   function Needed (P : Pattern_Matcher; Target : Address) return Boolean
   is (Cut (P, 0, P.Used) = P.Used and then Needs (P, Target, 0, P.Used))
   with Ghost => Static;

   procedure Reject_Tail
     (P      : Pattern_Matcher;
      Target : Address;
      Data   : String;
      W      : Span;
      Base   : Natural)
   with
     Ghost => Static,
     Pre   =>
       W.Hi <= Data'Length
       and then Base >= W.Lo
       and then Missing (P, Target, Data, W, Base)
       and then Needed (P, Target),
     Post  =>
       (for all I in Base .. Last_Start (Data, W) =>
          Try_From (P, Data, W, I) = Model.All_Matches'[others => No_Match])
   is
   begin
      for I in reverse Base .. Last_Start (Data, W) loop
         Exclude (P, Target, Data, W, Initial (P, I));
         pragma
           Loop_Invariant
             (for all K in I .. Last_Start (Data, W) =>
                Try_From (P, Data, W, K)
                = Model.All_Matches'[others => No_Match]);
      end loop;
   end Reject_Tail;

   --  Follow a mandatory group or its continuation. Analysis is optional
   --  and has a small fixed budget independent of the nesting limit.
   function Look
     (P                    : Pattern_Matcher;
      PC, Stop             : Address;
      Fuel                 : Natural;
      Variable, Group_Tail : Boolean) return Address
   with
     Subprogram_Variant => (Decreases => Fuel),
     Post               =>
       (Static =>
          (if Look'Result /= Absent
           then
             Needs (P, Look'Result, PC, Stop)
             and then Decode (P.Code, Look'Result).Op in Literal | Class))
   is
   begin
      if Fuel = 0 or PC >= Stop then
         return Absent;
      end if;
      declare
         H     : constant Instruction := Decode (P.Code, PC);
         After : constant Address := Next (PC, Stop, H);
      begin
         if H.Op = Open then
            declare
               K     : constant Address := Find (P.Code, After, Stop, Closing);
               Close : constant Instruction := Decode (P.Code, K);
            begin
               if K = Stop then
                  return Absent;
               elsif Close.Repeat.Low > 0 and then Cut (P, After, K) = K then
                  return Look (P, After, K, Fuel - 1, Variable, False);
               end if;
               return
                 Look (P, Next (K, Stop, Close), Stop, Fuel - 1, True, True);
            end;
         elsif H.Repeat.Low > 0
           and then ((H.Op = Literal and Variable)
                     or else (H.Op = Class and Group_Tail))
           and then (After < Stop or else not Final_Byte (P, PC))
         then
            return PC;
         else
            return
              Look
                (P,
                 After,
                 Stop,
                 Fuel - 1,
                 Variable or H.Repeat /= Once,
                 False);
         end if;
      end;
   end Look;

   procedure Miss_End
     (P : Pattern_Matcher; T : Address; Data : String; W : Span)
   with
     Ghost => Static,
     Pre   =>
       W.Hi <= Data'Length
       and then Decode (P.Code, T).Op in Literal | Class
       and then Final_Byte (P, T)
       and then (if W.Lo < W.Hi and then W.Hi = Data'Length
                 then
                   not Accepts
                         (P,
                          (T, Decode (P.Code, T), None),
                          Data,
                          W,
                          W.Hi - 1)),
     Post  => Missing (P, T, Data, W, W.Lo)
   is
      H : constant Instruction := Decode (P.Code, T);
   begin
      for I in reverse W.Lo .. W.Hi loop
         if I = Data'Length - 1 and then Accepts (P, (T, H, None), Data, W, I)
         then
            pragma Assert (I < W.Hi);
            pragma Assert (W.Hi = Data'Length and I = W.Hi - 1);
            pragma Assert (False);
         end if;
         pragma Loop_Invariant (Missing (P, T, Data, W, I));
      end loop;
   end Miss_End;

   function Bound (P : Pattern_Matcher; Data : String; W : Span) return Natural
   is
      T    : constant Address := Look (P, 0, P.Used, 10, False, False);
      Last : constant Natural := Last_Start (Data, W) + 1;
   begin
      if T = Absent then
         return Last;
      end if;
      declare
         H : constant Instruction := Decode (P.Code, T);
      begin
         if Final_Byte (P, T) then
            if W.Lo < W.Hi
              and then W.Hi = Data'Length
              and then Accepts (P, (T, H, None), Data, W, W.Hi - 1)
            then
               return Last;
            end if;
            Miss_End (P, T, Data, W);
         elsif H.Op = Literal and then not Caseless (P.Flags) then
            for I in reverse W.Lo .. W.Hi - 1 loop
               if Byte (Data, I) = H.Arg then
                  Reject_Tail (P, T, Data, W, I + 1);
                  return I + 1;
               end if;
               pragma Loop_Invariant (Static => Missing (P, T, Data, W, I));
            end loop;
            pragma Assert (Static => Missing (P, T, Data, W, W.Lo));
         elsif H.Op = Class and then T + Cost (H) <= Natural (P.Size) then
            for I in reverse W.Lo .. W.Hi - 1 loop
               if Bitmap (P.Code, T + Header_Size (H) + 1, Byte (Data, I)) then
                  Reject_Tail (P, T, Data, W, I + 1);
                  return I + 1;
               end if;
               pragma Loop_Invariant (Static => Missing (P, T, Data, W, I));
            end loop;
            pragma Assert (Static => Missing (P, T, Data, W, W.Lo));
         else
            return Last;
         end if;
      end;
      Reject_Tail (P, T, Data, W, W.Lo);
      return W.Lo;
   end Bound;
end Spark_Regpat.Requirements;
