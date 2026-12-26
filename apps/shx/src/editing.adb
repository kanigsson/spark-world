package body Editing
  with SPARK_Mode
is
   procedure Replace
     (Buffer          : in out Text;
      N               : in out Length;
      From, Until_Pos : Position;
      Item            : Wide_Wide_String;
      Accepted        : out Boolean)
   is
      Keep : constant Length := N - (Until_Pos - From);
   begin
      Accepted := Item'Length <= Max - Keep;
      if Accepted then
         Buffer (From + Item'Length .. Keep + Item'Length) :=
           Buffer (Until_Pos .. N);
         Buffer (From .. From - 1 + Item'Length) := Item;
         N := Keep + Item'Length;
      end if;
   end Replace;

   function Start (B : Text; P : Position) return Position is
      Q : Position := P;
   begin
      while Q > 1 and then B (Q - 1) /= LF loop
         Q := Q - 1;
         pragma Loop_Variant (Decreases => Q);
         pragma
           Loop_Invariant
             (Q < P and then (for all I in Q .. P - 1 => B (I) /= LF));
      end loop;
      return Q;
   end Start;

   function Finish (B : Text; N : Length; P : Position) return Position is
      Q : Position := P;
   begin
      while Q <= N and then B (Q) /= LF loop
         Q := Q + 1;
         pragma Loop_Variant (Increases => Q);
         pragma
           Loop_Invariant
             (Q in P + 1 .. N + 1
                and then (for all I in P .. Q - 1 => B (I) /= LF));
      end loop;
      return Q;
   end Finish;

   type Category is (Space, Word, Punctuation);
   function Kind (C : Wide_Wide_Character) return Category
   is (if C in LF | HT | ' '
       then Space
       elsif C in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_'
         or else Wide_Wide_Character'Pos (C) >= 128
       then Word
       else Punctuation);

   procedure Move
     (B      : Text;
      N      : Length;
      S      : in out Selection;
      Goal   : in out Position;
      How    : Motion;
      Extend : Boolean;
      Count  : Positive)
   is
      P      : Position := S.Head;
      A      : Position := (if Extend then S.Anchor else P);
      Q, Old : Position;
   begin
      if How = All_Text then
         S := (1, Positive'Max (1, N));
         Goal := S.Head - Start (B, S.Head) + 1;
         return;
      elsif How = Whole_Line then
         A := Start (B, First (S));
         P := Last (S);
         --  Repeated x extends an already complete line selection.
         if A = First (S) and then P > A and then P <= N and then B (P) = LF
         then
            P := P + 1;
         end if;
      elsif How in Next_Word | Word_End
        and then S.Head > S.Anchor
        and then P < N
      then
         --  Advance past the inclusive end of the previous selection.
         P := P + 1;
         if not Extend then
            A := P;
         end if;
      elsif How = Top then
         P := 1;
      end if;
      for Step in 1 .. Count loop
         pragma Loop_Invariant (P <= N + 1 and A <= N + 1);
         pragma
           Loop_Invariant (if Extend and How /= Whole_Line then A = S.Anchor);
         Old := P;
         case How is
            when Left                 =>
               if P > 1 and then B (P - 1) /= LF then
                  P := P - 1;
               end if;

            when Right                =>
               if P <= N and then B (P) /= LF then
                  P := P + 1;
               end if;

            when Home                 =>
               P := Start (B, P);

            when Line_End             =>
               P := Finish (B, N, P);

            when Bottom               =>
               P := Start (B, N + 1);

            when Top | Down           =>
               exit when How = Top and then Step = Count;
               Q := Finish (B, N, P);
               exit when Q > N;
               P := Q + 1;
               if How = Down then
                  P := Integer'Min (Finish (B, N, P), P + Goal - 1);
               end if;

            when Up                   =>
               Q := Start (B, P);
               exit when Q = 1;
               P := Integer'Min (Q - 1, Start (B, Q - 1) + Goal - 1);

            when Whole_Line           =>
               Q := Finish (B, N, P);
               if Q > N then
                  P := Integer'Max (A, N);
                  exit;
               end if;
               P := Q;
               exit when Step = Count;
               P := P + 1;

            when Previous_Word        =>
               exit when P = 1;
               if not Extend and then Step = 1 then
                  A := P - 1;
               end if;
               P := P - 1;
               while P > 1 and then Kind (B (P)) = Space loop
                  pragma Loop_Variant (Decreases => P);
                  pragma Loop_Invariant (P <= N);
                  P := P - 1;
               end loop;
               while P > 1 and then Kind (B (P - 1)) = Kind (B (P)) loop
                  pragma Loop_Variant (Decreases => P);
                  pragma Loop_Invariant (P <= N);
                  P := P - 1;
               end loop;

            when Next_Word | Word_End =>
               exit when P > N;
               if Step > 1
                 or else (How = Word_End
                          and then P < N
                          and then Kind (B (P)) /= Kind (B (P + 1)))
               then
                  exit when P = N;
                  P := P + 1;
               end if;
               if How = Word_End then
                  while P < N and then Kind (B (P)) = Space loop
                     P := P + 1;
                     pragma Loop_Variant (Increases => P);
                     pragma Loop_Invariant (P <= N);
                  end loop;
               end if;
               while P < N and then Kind (B (P)) = Kind (B (P + 1)) loop
                  P := P + 1;
                  pragma Loop_Variant (Increases => P);
                  pragma Loop_Invariant (P <= N);
               end loop;
               if How = Next_Word then
                  while P < N and then Kind (B (P + 1)) = Space loop
                     P := P + 1;
                     pragma Loop_Variant (Increases => P);
                     pragma Loop_Invariant (P <= N);
                  end loop;
               end if;

            when All_Text             =>
               null;
         end case;
         exit when P = Old and then How not in Next_Word | Word_End;
      end loop;
      if not Extend
        and then How not in Whole_Line | Next_Word | Previous_Word | Word_End
      then
         A := P;
      end if;
      S := (A, P);
      if How not in Up | Down then
         Goal := P - Start (B, P) + 1;
      end if;
   end Move;
end Editing;
