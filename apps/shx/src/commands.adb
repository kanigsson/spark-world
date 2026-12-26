package body Commands
  with SPARK_Mode
is
   function Plan
     (B : Text; N : Length; S : Selection; Op : Action; Linewise : Boolean)
      return Splice
   is
      Lo   : constant Position := First (S);
      Hi   : constant Position := Integer'Min (Last (S), N) + 1;
      P    : Position := S.Head;
      A, Q : Position;
   begin
      case Op is
         when Insert                             =>
            P := Lo;

         when Append                             =>
            P := Hi;

         when Cut | Change | Substitute          =>
            return (Lo, Hi, others => <>);

         when Type_Char                          =>
            null;

         when Erase_Left                         =>
            return (Integer'Max (1, P - 1), P, others => <>);

         when Erase_Right                        =>
            return (P, Integer'Min (N + 1, P + 1), others => <>);

         when Paste_Before                       =>
            P := (if Linewise then Start (B, Lo) else Lo);

         when Paste_After                        =>
            P :=
              (if Linewise
               then Integer'Min (N + 1, Finish (B, N, Last (S)) + 1)
               else Hi);

         when Open_Above | Open_Below | New_Line =>
            A := Start (B, P);
            Q := A;
            while Q <= N
              and then (Op /= New_Line or Q < P)
              and then B (Q) in ' ' | HT
            loop
               Q := Q + 1;
               pragma Loop_Invariant (Q in A .. N + 1);
               pragma Loop_Variant (Increases => Q);
            end loop;
            if Op = Open_Above then
               P := A;
            elsif Op = Open_Below then
               P := Finish (B, N, P);
            end if;
            return (P, P, A, Q - A);
      end case;
      return (P, P, others => <>);
   end Plan;

   function After
     (Op : Action; From : Position; Size : Length; Add_Break : Boolean)
      return Selection is
   begin
      if Op in Paste_After | Paste_Before | Substitute and then Size > 0 then
         return (From + Boolean'Pos (Add_Break), From + Size - 1);
      elsif Op = Open_Above then
         return (others => From + Size - 1);
      else
         return (others => From + Size);
      end if;
   end After;

   function Find
     (B        : Text;
      N        : Length;
      From     : Position;
      Pattern  : Wide_Wide_String;
      Backward : Boolean) return Natural
   is
      P : Position := From;
   begin
      for I in 1 .. N loop
         pragma Loop_Invariant (P <= N + 1);
         if Backward then
            P := (if P = 1 then N else P - 1);
         else
            P := (if P >= N then 1 else P + 1);
         end if;
         if P + Pattern'Length - 1 <= N
           and then B (P .. P + Pattern'Length - 1) = Pattern
         then
            return P;
         end if;
      end loop;
      return 0;
   end Find;
end Commands;
