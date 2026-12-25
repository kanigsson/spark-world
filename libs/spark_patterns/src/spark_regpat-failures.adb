package body Spark_Regpat.Failures
  with SPARK_Mode
is
   --  Compare every control field other than position and budget.
   --  Accept only the saturated budget at that exact position.
   function Key (T : Point) return Point
   is ((T with delta Pos => 0, High => 0))
   with Inline;

   function Eligible (W : Span; S : State) return Boolean
   is (S.Top = 0
       and then S.Here.Kind = Group
       and then S.Here.Pos <= W.Hi
       and then S.Here.High = Wide (W.Hi - S.Here.Pos) + 1)
   with Inline;

   function Represents (W : Span; C : Cache; I : Natural) return State
   is ((C.Depth,
        0,
        (C.Key with delta Pos => I, High => Wide (W.Hi - I) + 1),
        others => <>))
   with Ghost => Static, Pre => I <= W.Hi;

   function Covers (C : Cache; X : Natural) return Boolean
   is (X in C.Lo .. C.Hi
       and then (C.Step = 1 or else (C.Hi - X) mod C.Step = 0))
   with Inline;

   function Sound
     (P : Pattern_Matcher; Data : String; W : Span; C : Cache) return Boolean
   is (C.Status /= Active
       or else (C.Lo <= C.Hi
                and then C.Hi <= W.Hi
                and then Covers (C, C.Lo)
                and then No_References (P)
                and then (for all I in C.Lo .. C.Hi =>
                            (if Covers (C, I)
                             then
                               Failed (P, Data, W, Represents (W, C, I))))));

   function Known (W : Span; C : Cache; S : State) return Boolean
   is (C.Status = Active
       and then Covers (C, S.Here.Pos)
       and then Eligible (W, S)
       and then S.Depth = C.Depth
       and then C.Key = Key (S.Here));

   procedure Justify
     (P : Pattern_Matcher; Data : String; W : Span; C : Cache; S : State)
   is
      R : constant State := Represents (W, C, S.Here.Pos);
   begin
      pragma Assert (R.Here = S.Here);
      Transfer (P, Data, W, R, S);
   end Justify;

   procedure Adjacent (N : Natural; Step : Positive; I : Positive)
   with
     Ghost => Static,
     Pre   => N mod Step = 0 and then I < Step and then N <= Natural'Last - I,
     Post  => (N + I) mod Step /= 0
   is
   begin
      pragma Assert ((N + I) mod Step = (N mod Step + I) mod Step);
   end Adjacent;

   procedure Gap (Before, After : Cache)
   with
     Ghost => Static,
     Pre   =>
       Before.Lo <= Before.Hi
       and then After.Hi = Before.Hi
       and then After.Lo < Before.Lo
       and then Before.Lo - After.Lo = After.Step
       and then (After.Hi - Before.Lo) mod After.Step = 0
       and then (Before.Lo = Before.Hi or Before.Step = After.Step),
     Post  =>
       (for all I in After.Lo .. After.Hi =>
          (if Covers (After, I) then I = After.Lo or Covers (Before, I)))
   is
   begin
      for I in After.Lo .. After.Hi loop
         if I > After.Lo and then I < Before.Lo then
            Adjacent (After.Hi - Before.Lo, After.Step, Before.Lo - I);
            pragma Assert (not Covers (After, I));
         end if;
         pragma
           Loop_Invariant
             (for all J in After.Lo .. I =>
                (if Covers (After, J)
                 then J = After.Lo or Covers (Before, J)));
      end loop;
   end Gap;

   procedure Lower (C : in out Cache; X : Natural)
   with
     Pre  =>
       C.Lo <= C.Hi
       and then Covers (C, C.Lo)
       and then X < C.Lo
       and then (C.Hi = C.Lo or else C.Lo - X = C.Step),
     Post =>
       C.Lo = X
       and then C.Hi = C.Hi'Old
       and then C.Key = C.Key'Old
       and then C.Depth = C.Depth'Old
       and then C.Status = C.Status'Old
       and then Covers (C, X)
       and then (for all I in X .. C.Hi =>
                   (if Covers (C, I) then I = X or Covers (C'Old, I)))
   is
      Old : constant Cache := C
      with Ghost => Static;
   begin
      C.Step := C.Lo - X;
      C.Lo := X;
      pragma Assert (Static => (C.Hi - Old.Lo) mod C.Step = 0);
      pragma Assert (Static => C.Hi - X = C.Hi - Old.Lo + C.Step);
      pragma Assert (Static => (C.Hi - X) mod C.Step = 0);
      Gap (Old, C);
   end Lower;

   procedure Restore
     (P : Pattern_Matcher; Data : String; W : Span; Before, After : Cache)
   with
     Ghost => Static,
     Pre   =>
       Sound (P, Data, W, Before)
       and then No_References (P)
       and then After.Lo <= After.Hi
       and then After.Hi <= W.Hi
       and then Covers (After, After.Lo)
       and then Failed (P, Data, W, Represents (W, After, After.Lo))
       and then (for all I in After.Lo .. After.Hi =>
                   (if Covers (After, I) and then I /= After.Lo
                    then
                      Before.Status = Active
                      and then Covers (Before, I)
                      and then After.Key = Before.Key
                      and then After.Depth = Before.Depth)),
     Post  => Sound (P, Data, W, After)
   is
   begin
      for I in After.Lo .. After.Hi loop
         if Covers (After, I) and then I /= After.Lo then
            pragma Assert (Failed (P, Data, W, Represents (W, Before, I)));
            Lemma_Same (Represents (W, After, I), Represents (W, Before, I));
         end if;
         pragma
           Loop_Invariant
             (for all J in After.Lo .. I =>
                (if Covers (After, J)
                 then Failed (P, Data, W, Represents (W, After, J))));
      end loop;
   end Restore;

   procedure Remember
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      C    : in out Cache;
      S    : State)
   is
      X   : constant Natural := S.Here.Pos;
      Old : constant Cache := C
      with Ghost => Static;
   begin
      if C.Status = Disabled or else not Eligible (W, S) then
         return;
      elsif C.Status = Cold and then not No_References (P) then
         C.Status := Disabled;
         return;
      end if;
      if C.Status = Active
        and then S.Depth = C.Depth
        and then C.Key = Key (S.Here)
        and then X <= C.Hi
      then
         --  A gap is not evidence of failure. Keep the longer suffix
         --  until another complete iteration extends it.
         if X >= C.Lo or else (C.Hi /= C.Lo and then C.Lo - X /= C.Step) then
            return;
         end if;
         Lower (C, X);
      else
         C := (Active, Key (S.Here), S.Depth, X, X, 1);
      end if;
      Transfer (P, Data, W, S, Represents (W, C, X));
      Restore (P, Data, W, Old, C);
   end Remember;
end Spark_Regpat.Failures;
