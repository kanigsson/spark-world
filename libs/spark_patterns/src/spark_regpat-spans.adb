with Spark_Regpat.Paths; use Spark_Regpat.Paths;
with Spark_Regpat.Rules; use Spark_Regpat.Rules;
with Spark_Regpat.Order; use Spark_Regpat.Order;

package body Spark_Regpat.Spans
  with SPARK_Mode
is
   --  Nesting may change the order in which captures are written.
   --  A suspended group remembers its start, and a completed capture
   --  must precede *both* ends of the current interval of retries.
   function Behind (S : State; Base : Natural) return Boolean
   is (Ready (S)
       and then Base <= Floor (S.Here)
       and then (for all I in 1 .. S.Top =>
                   S.Frames (I).Pos in Base .. Floor (S.Here))
       and then (for all R of S.Captures =>
                   R = None or else Inside (R, Base, Floor (S.Here))));

   procedure Step (S : State; J : Jump; Base : Natural)
   with
     Pre  => Behind (S, Base) and then Progress (S, J) and then Forward (S, J),
     Post => Behind (Child (S, J), Base)
   is
      R : constant State := Child (S, J);
   begin
      if J.Edit = Pop then
         pragma Assert (Head (S).Pos in Base .. S.Here.Pos);
      end if;
      pragma
        Assert
          (for all I in 1 .. R.Top =>
             R.Frames (I).Pos in Base .. Floor (R.Here));
      for I in R.Captures'Range loop
         pragma
           Loop_Invariant
             (for all K in 1 .. I - 1 =>
                R.Captures (K) = None
                or else Inside (R.Captures (K), Base, Floor (R.Here)));
         if J.Edit = Pop and then Head (S).Slot = I then
            pragma Assert (R.Captures (I) = (Head (S).Pos, S.Here.Pos));
         else
            pragma Assert (R.Captures (I) = S.Captures (I));
         end if;
      end loop;
   end Step;

   procedure Tree
     (P : Pattern_Matcher; Data : String; W : Span; S : State; Base : Natural)
   with
     Pre                => Valid (Data, W, S) and then Behind (S, Base),
     Post               =>
       Contained (Solve (P, Data, W, S), Base, W.Hi, S.Count),
     Subprogram_Variant => (Decreases => Rank (S))
   is
      E : constant Edges := Expand (P, Data, W, S);
   begin
      if E.Kind = Hit then
         pragma Assert (Contained (Success (S), Base, W.Hi, S.Count));
      elsif E.Kind in Single | Fork then
         Step (S, E.First, Base);
         Tree (P, Data, W, Child (S, E.First), Base);
         if E.Kind = Fork then
            Step (S, E.Second, Base);
            Tree (P, Data, W, Child (S, E.Second), Base);
         end if;
      end if;
   end Tree;

   procedure Trial
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural) is
   begin
      Tree (P, Data, W, Initial (P, Base), Base);
   end Trial;
end Spark_Regpat.Spans;
