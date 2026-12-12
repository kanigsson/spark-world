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
      N        : constant Natural := Model'Last;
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

      procedure Inspect (What : out Action; Choice : out Literal)
      with
        Pre  => Context_OK,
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
         First : Natural;
      begin
         What := Done;
         Choice := 1;
         for C in Ends'Range loop
            First := 0;
            for I in Start (Ends, C) .. Ends (C) loop
               if not Fixed (abs Literals (I)) then
                  if First /= 0 then
                     What := Decide;
                     Choice := Literals (I);
                     exit;
                  end if;
                  First := I;
               elsif Holds (Literals (I), Model) then
                  exit;
               end if;
               pragma Loop_Invariant (What in Done | Decide);
               pragma
                 Loop_Invariant
                   (if What = Decide
                      then
                        abs Choice in 1 .. N and then not Fixed (abs Choice));
               pragma
                 Loop_Invariant
                   (First = 0
                      or else (First in Start (Ends, C) .. I
                               and then not Fixed (abs Literals (First))));
               pragma
                 Loop_Invariant
                   (for all J in Start (Ends, C) .. I =>
                      (if J /= First
                       then
                         Fixed (abs Literals (J))
                         and not Holds (Literals (J), Model)));
               if I = Ends (C) then
                  if First = 0 then
                     What := Conflict;
                  else
                     What := Force;
                     Choice := Literals (First);
                  end if;
                  return;
               end if;
            end loop;
            if Start (Ends, C) > Ends (C) then
               What := Conflict;
               return;
            end if;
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

      procedure Explore (Answer : out Verdict)
      with
        Pre                => Context_OK,
        Post               =>
          Fixed = Fixed'Old
          and then (if Answer = Satisfiable
                    then Satisfies (Literals, Ends, Model)
                    else Model = Model'Old and then not Compatible),
        Subprogram_Variant => (Decreases => Remaining (Fixed));

      procedure Explore (Answer : out Verdict) is
         What   : Action;
         Choice : Literal;
      begin
         Inspect (What, Choice);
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
                  Explore (Answer);
                  if Answer = Unsatisfiable and then What = Decide then
                     Decrease (Prev, Fixed, V);
                     Model (V) := Choice < 0;
                     Explore (Answer);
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
      Explore (Result);
      pragma Assert (for all B of Fixed => not B);
   end Solve;
end SAT.Engine;
