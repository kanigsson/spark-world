with Ada.Unchecked_Deallocation;
with SAT.Watches;

package body SAT.Engine
  with SPARK_Mode
is
   function Count (Fixed : Assignment; K : Natural) return Natural
   with
     Ghost,
     Pre                => Fixed'First = 1 and then K <= Fixed'Last,
     Post               => Count'Result <= K,
     Subprogram_Variant => (Decreases => K);
   function Count (Fixed : Assignment; K : Natural) return Natural
   is (if K = 0
       then 0
       else Count (Fixed, K - 1) + Boolean'Pos (not Fixed (K)));

   function Remaining (Fixed : Assignment) return Natural
   is (Count (Fixed, Fixed'Last))
   with Ghost, Pre => Fixed'First = 1 and then Fixed'Last >= 0;

   procedure Decrease (Before, After : Assignment; V : Variable)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and then Before'Last in V .. Max_Variables
       and then After'First = 1
       and then After'Last = Before'Last
       and then not Before (V)
       and then After (V)
       and then (for all I in Before'Range =>
                   (if I /= V then Before (I) = After (I))),
     Post => Remaining (After) < Remaining (Before)
   is
   begin
      for I in Before'Range loop
         pragma
           Loop_Invariant
             (Count (Before, I)
                = Count (After, I) + (if I >= V then 1 else 0));
      end loop;
   end Decrease;

   type Action is (Done, Conflict, Force, Decide);

   procedure Solve
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : out Verdict;
      Model    : out Assignment)
   is
      N     : constant Natural := Model'Last;
      type Index_Access is access Watches.Table;
      procedure Free is new
        Ada.Unchecked_Deallocation (Watches.Table, Index_Access);
      Index : Index_Access := new Watches.Table (N, Ends'Last);

      Fixed    : Assignment (1 .. N) := [others => False];
      W        : constant Assignment := Example (Literals, Ends, N)
      with Ghost;
      Possible : constant Boolean := Satisfies (Literals, Ends, W)
      with Ghost;

      function Context_OK return Boolean
      is (Model'First = 1
          and then Model'Last = N
          and then Valid (N, Literals, Ends)
          and then W'First = 1
          and then W'Last = N
          and then Possible = Satisfies (Literals, Ends, W))
      with Ghost;
      function Compatible return Boolean
      is (Possible
          and then (for all V in Fixed'Range =>
                      (if Fixed (V) then Model (V) = W (V))))
      with Ghost, Pre => Context_OK;

      type Step is record
         What   : Action;
         Choice : Literal;
      end record;

      function Blocked (L : Literal) return Boolean
      is (Fixed (abs L) and then not Holds (L, Model))
      with Ghost, Pre => Context_OK and then abs L in 1 .. N;

      --  One surviving occurrence forces its variable. Two occurrences
      --  suffice for a split, even when they name the same variable.
      function Examine (Row : Literal_Array) return Step
      with
        Pre  => Context_OK and then (for all L of Row => abs L in 1 .. N),
        Post =>
          (declare
             S : constant Step := Examine'Result;
           begin
             (case S.What is
                when Done           => (for some L of Row => Holds (L, Model)),
                when Conflict       => (for all L of Row => Blocked (L)),
                when Force | Decide =>
                  abs S.Choice in 1 .. N
                  and then not Fixed (abs S.Choice)
                  and then (if S.What = Force
                            then
                              (for all L of Row =>
                                 L = S.Choice or else Blocked (L)))))
      is
         First : Natural := 0;
      begin
         for I in Row'Range loop
            if not Fixed (abs Row (I)) then
               if First /= 0 then
                  return (Decide, Row (I));
               end if;
               First := I;
            elsif Holds (Row (I), Model) then
               return (Done, 1);
            end if;
            pragma
              Loop_Invariant
                (First = 0
                   or else (First in Row'First .. I
                            and then not Fixed (abs Row (First))));
            pragma
              Loop_Invariant
                (for all J in Row'First .. I =>
                   (if J /= First then Blocked (Row (J))));
         end loop;
         return (if First = 0 then (Conflict, 1) else (Force, Row (First)));
      end Examine;

      function Check_Clause (C : Positive) return Step
      with
        Pre  => Context_OK and then C in Ends'Range,
        Post =>
          (declare
             S : constant Step := Check_Clause'Result;
           begin
             (case S.What is
                when Done           =>
                  (for some I in Start (Ends, C) .. Ends (C) =>
                     Holds (Literals (I), Model)),
                when Conflict       => not Compatible,
                when Force | Decide =>
                  abs S.Choice in 1 .. N
                  and then not Fixed (abs S.Choice)
                  and then (if S.What = Force and then Compatible
                            then Holds (S.Choice, W))))
      is
      begin
         return Examine (Literals (Start (Ends, C) .. Ends (C)));
      end Check_Clause;

      procedure Inspect
        (Hint : Natural; What : out Action; Choice : out Literal)
      with
        Pre  => Context_OK and then Hint <= Ends'Last,
        Post =>
          (case What is
             when Done           => Satisfies (Literals, Ends, Model),
             when Conflict       => not Compatible,
             when Force | Decide =>
               abs Choice in 1 .. N
               and then not Fixed (abs Choice)
               and then (if What = Force and then Compatible
                         then Holds (Choice, W)))
      is
         S : Step;
      begin
         if Hint /= 0 then
            S := Check_Clause (Hint);
            if S.What in Force | Conflict then
               What := S.What;
               Choice := S.Choice;
               return;
            end if;
         end if;
         What := Done;
         Choice := 1;
         for C in Ends'Range loop
            S := Check_Clause (C);
            case S.What is
               when Done             =>
                  null;

               when Decide           =>
                  What := Decide;
                  Choice := S.Choice;

               when Force | Conflict =>
                  What := S.What;
                  Choice := S.Choice;
                  return;
            end case;
            pragma Loop_Invariant (What in Done | Decide);
            pragma
              Loop_Invariant
                (if What = Decide
                   then abs Choice in 1 .. N and then not Fixed (abs Choice));
            pragma
              Loop_Invariant
                (if What = Done
                   then
                     (for all K in 1 .. C =>
                        (for some J in Start (Ends, K) .. Ends (K) =>
                           Holds (Literals (J), Model))));
         end loop;
      end Inspect;

      procedure Explore (Trigger : Integer; Answer : out Verdict)
      with
        Pre                =>
          Context_OK
          and then Trigger in -N .. N
          and then Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last,
        Post               =>
          Index /= null
          and then Index.Variables = N
          and then Index.Clauses = Ends'Last
          and then Fixed = Fixed'Old
          and then (if Answer = Satisfiable
                    then Satisfies (Literals, Ends, Model)
                    else Model = Model'Old and then not Compatible),
        Subprogram_Variant => (Decreases => Remaining (Fixed));

      procedure Explore (Trigger : Integer; Answer : out Verdict) is
         What   : Action;
         Choice : Literal;
         Hint   : Natural := 0;
      begin
         if Trigger /= 0 then
            Watches.Probe
              (Index.all, Literals, Ends, Fixed, Model, Trigger, Hint);
         end if;
         Inspect (Hint, What, Choice);
         case What is
            when Done           =>
               Answer := Satisfiable;

            when Conflict       =>
               Answer := Unsatisfiable;

            when Force | Decide =>
               declare
                  V    : constant Variable := abs Choice;
                  Old  : constant Boolean := Model (V);
                  Prev : constant Assignment := Fixed
                  with Ghost;
               begin
                  Fixed (V) := True;
                  Decrease (Prev, Fixed, V);
                  Model (V) := Choice > 0;
                  Explore (-Choice, Answer);
                  if Answer = Unsatisfiable and then What = Decide then
                     Decrease (Prev, Fixed, V);
                     Model (V) := Choice < 0;
                     Explore (Choice, Answer);
                  end if;
                  Fixed (V) := False;
                  if Answer = Unsatisfiable then
                     Model (V) := Old;
                  end if;
               end;
         end case;
      end Explore;
   begin
      Model := [others => False];
      Watches.Build (Index.all, Literals, Ends);
      Explore (0, Result);
      Free (Index);
      pragma Assert (for all B of Fixed => not B);
   end Solve;
end SAT.Engine;
