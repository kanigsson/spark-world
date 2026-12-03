package body Sequence_Diffs.Alignments
  with SPARK_Mode
is
   subtype Grid_Score is Score range -(2**61) .. 2**61;
   type Direction is (Restart, Diagonal, Up, Left);

   function Available (P : Position; D : Direction) return Boolean
   is (case D is
         when Restart  => True,
         when Diagonal => P.X > 0 and then P.Y > 0,
         when Up       => P.X > 0,
         when Left     => P.Y > 0);

   function Before (P : Position; D : Direction) return Position
   is (case D is
         when Diagonal => (P.X - 1, P.Y - 1),
         when Up       => (P.X - 1, P.Y),
         when Left     => (P.X, P.Y - 1),
         when Restart  => P)
   with Pre => Available (P, D);

   function Tight
     (A, B    : Sequence;
      P       : Position;
      Method  : Algorithm;
      Weights : Scoring;
      D       : Direction) return Boolean
   is (if D = Restart
       then
         (Method = Smith_Waterman or else P = (0, 0))
         and then Best_End (A, B, P, Method, Weights) = 0
       else
         Available (P, D)
         and then Best_End (A, B, P, Method, Weights)
                  = Best_End (A, B, Before (P, D), Method, Weights)
                    + (if D = Diagonal
                       then Pair_Score (A, B, P, Weights)
                       else -Score (Weights.Gap_Penalty)))
   with Ghost, Pre => Inside (A, B, P);

   procedure Choose
     (A, B                   : Sequence;
      P                      : Position;
      Method                 : Algorithm;
      Weights                : Scoring;
      North, West, Northwest : Grid_Score;
      D                      : out Direction;
      Value                  : out Score)
   with
     Pre  =>
       Inside (A, B, P)
       and then (if P.X > 0
                 then North = Best_End (A, B, (P.X - 1, P.Y), Method, Weights))
       and then (if P.Y > 0
                 then West = Best_End (A, B, (P.X, P.Y - 1), Method, Weights))
       and then (if P.X > 0 and then P.Y > 0
                 then
                   Northwest
                   = Best_End (A, B, (P.X - 1, P.Y - 1), Method, Weights)),
     Post =>
       Value = Best_End (A, B, P, Method, Weights)
       and then Tight (A, B, P, Method, Weights, D)
   is
      Gap      : constant Score := Score (Weights.Gap_Penalty);
      Paired   : constant Score :=
        (if P.X > 0 and then P.Y > 0
         then Northwest + Pair_Score (A, B, P, Weights)
         else Score'First);
      Deleted  : constant Score :=
        (if P.X > 0 then North - Gap else Score'First);
      Inserted : constant Score :=
        (if P.Y > 0 then West - Gap else Score'First);
   begin
      Value := Score'Max (Paired, Score'Max (Deleted, Inserted));
      if (Method = Smith_Waterman or else P = (0, 0)) and then Value <= 0 then
         Value := 0;
         D := Restart;
      elsif Value = Paired then
         D := Diagonal;
      elsif Value = Deleted then
         D := Up;
      else
         D := Left;
      end if;
   end Choose;

   type Directions is array (Count range <>) of Direction with Pack;
   type Scores is array (Count range <>) of Grid_Score;

   function Row_Tight
     (A, B    : Sequence;
      Method  : Algorithm;
      Weights : Scoring;
      I       : Count;
      T       : Directions) return Boolean
   is (for all Y in T'Range => Tight (A, B, (I, Y), Method, Weights, T (Y)))
   with Ghost, Pre => I <= A'Length and then T'Last <= B'Length;

   procedure Fill_Row
     (A, B    : Sequence;
      Method  : Algorithm;
      Weights : Scoring;
      I       : Count;
      Row     : in out Scores;
      T       : out Directions;
      Peak    : in out Position;
      Highest : in out Grid_Score)
   with
     Pre  =>
       I <= A'Length
       and then Row'First = 0
       and then Row'Last = B'Length
       and then T'First = 0
       and then T'Last = B'Length
       and then Inside (A, B, Peak)
       and then Highest = Best_End (A, B, Peak, Method, Weights)
       and then (if I > 0
                 then
                   (for all J in Row'Range =>
                      Row (J) = Best_End (A, B, (I - 1, J), Method, Weights))),
     Post =>
       Row_Tight (A, B, Method, Weights, I, T)
       and then Inside (A, B, Peak)
       and then Highest = Best_End (A, B, Peak, Method, Weights)
       and then Highest >= Highest'Old
       and then (for all J in Row'Range =>
                   Row (J) = Best_End (A, B, (I, J), Method, Weights)
                   and then Row (J) <= Highest)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Tight);
      North           : Grid_Score;
      Northwest, West : Grid_Score := 0;
      D               : Direction;
      V               : Score;
   begin
      T := [others => Restart];
      for J in Row'Range loop
         pragma
           Loop_Invariant
             (Inside (A, B, Peak)
                and then Highest = Best_End (A, B, Peak, Method, Weights));
         pragma Loop_Invariant (Highest >= Highest'Loop_Entry);
         pragma
           Loop_Invariant
             (if J > 0
                then West = Best_End (A, B, (I, J - 1), Method, Weights));
         pragma
           Loop_Invariant
             (if J > 0 and then I > 0
                then
                  Northwest
                  = Best_End (A, B, (I - 1, J - 1), Method, Weights));
         pragma
           Loop_Invariant
             (if I > 0
                then
                  (for all Y in J .. Row'Last =>
                     Row (Y) = Best_End (A, B, (I - 1, Y), Method, Weights)));
         pragma
           Loop_Invariant
             (for all Y in 0 .. J - 1 =>
                Row (Y) = Best_End (A, B, (I, Y), Method, Weights)
                and then Row (Y) <= Highest);
         pragma
           Loop_Invariant
             (for all Y in 0 .. J - 1 =>
                Tight (A, B, (I, Y), Method, Weights, T (Y)));
         North := Row (J);
         Choose (A, B, (I, J), Method, Weights, North, West, Northwest, D, V);
         T (J) := D;
         Row (J) := V;
         if V > Highest then
            Highest := V;
            Peak := (I, J);
         end if;
         Northwest := North;
         West := V;
      end loop;
   end Fill_Row;

   procedure Prepend
     (A, B        : Sequence;
      Method      : Algorithm;
      Weights     : Scoring;
      Finish, Old : Position;
      Value       : Grid_Score;
      D           : Direction;
      Path        : in out Moves;
      First       : in out Positive)
   with
     Pre  =>
       Inside (A, B, Finish)
       and then Old.X <= Finish.X
       and then Old.Y <= Finish.Y
       and then D /= Restart
       and then Tight (A, B, Old, Method, Weights, D)
       and then Path'First = 1
       and then Path'Last < Integer'Last
       and then First in 2 .. Path'Length + 1
       and then Follows
                  (A,
                   B,
                   Weights,
                   Old,
                   Finish,
                   Path (First .. Path'Last),
                   Value - Best_End (A, B, Old, Method, Weights)),
     Post =>
       First = First'Old - 1
       and then Follows
                  (A,
                   B,
                   Weights,
                   Before (Old, D),
                   Finish,
                   Path (First .. Path'Last),
                   Value - Best_End (A, B, Before (Old, D), Method, Weights))
   is
      Tail : constant Moves := Path (First .. Path'Last)
      with Ghost;
   begin
      First := First - 1;
      Path (First) :=
        (case D is
           when Diagonal => Pair,
           when Up       => Delete,
           when others   => Insert);
      pragma Assert (Path (First + 1 .. Path'Last) = Tail);
      pragma
        Assert
          (Follows
             (A,
              B,
              Weights,
              Old,
              Finish,
              Path (First + 1 .. Path'Last),
              Value - Best_End (A, B, Old, Method, Weights)));
   end Prepend;

   procedure Empty_Bound
     (A, B : Sequence; Method : Algorithm; Weights : Scoring; Value : Score)
   with
     Ghost,
     Pre  => B'Length <= Max_Length,
     Post => Bounds_Rows (A, B, Method, Weights, -1, Value)
   is
   begin
      null;
   end Empty_Bound;

   procedure Extend_Maximum
     (A, B              : Sequence;
      Method            : Algorithm;
      Weights           : Scoring;
      I                 : Count;
      Previous, Current : Score)
   with
     Ghost,
     Pre  =>
       I <= A'Length
       and then B'Length <= Max_Length
       and then Previous <= Current
       and then Bounds_Rows (A, B, Method, Weights, I - 1, Previous)
       and then (for all Y in 0 .. B'Length =>
                   Best_End (A, B, (I, Y), Method, Weights) <= Current),
     Post => Bounds_Rows (A, B, Method, Weights, I, Current)
   is
   begin
      null;
   end Extend_Maximum;

   procedure Align
     (A, B    : Sequence;
      Method  : Algorithm;
      Weights : Scoring;
      Path    : out Moves;
      Item    : out Alignment)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Bounds_Rows);
      subtype Trace_Row is Directions (0 .. B'Length);
      T            : array (0 .. A'Length) of Trace_Row :=
        [others => [others => Restart]];
      Row          : Scores (0 .. B'Length) := [others => 0];
      Here, Finish : Position;
      First        : Positive := Path'Length + 1;
      Value        : Grid_Score := 0;
   begin
      Finish := (0, 0);
      Empty_Bound (A, B, Method, Weights, Value);
      for I in T'Range loop
         pragma
           Loop_Invariant
             (Inside (A, B, Finish)
                and then Value = Best_End (A, B, Finish, Method, Weights));
         pragma
           Loop_Invariant
             (for all X in 0 .. I - 1 =>
                Row_Tight (A, B, Method, Weights, X, T (X)));
         pragma
           Loop_Invariant (Bounds_Rows (A, B, Method, Weights, I - 1, Value));
         pragma
           Loop_Invariant
             (if I > 0
                then
                  (for all Y in Row'Range =>
                     Row (Y) = Best_End (A, B, (I - 1, Y), Method, Weights)));
         declare
            Previous : constant Score := Value
            with Ghost;
         begin
            Fill_Row (A, B, Method, Weights, I, Row, T (I), Finish, Value);
            pragma
              Assert
                (for all Y in Row'Range =>
                   Best_End (A, B, (I, Y), Method, Weights) <= Value);
            Extend_Maximum (A, B, Method, Weights, I, Previous, Value);
         end;
      end loop;
      pragma
        Assert
          (for all Y in Row'Range =>
             Row (Y) = Best_End (A, B, (A'Length, Y), Method, Weights));
      if Method = Needleman_Wunsch then
         Finish := (A'Length, B'Length);
         Value := Row (Row'Last);
      else
         pragma Assert (Bounds_Rows (A, B, Method, Weights, A'Length, Value));
      end if;
      pragma Assert (Value = Best_End (A, B, Finish, Method, Weights));
      Here := Finish;
      Path := [others => Pair];
      pragma
        Assert
          (Follows
             (A, B, Weights, Here, Finish, Path (First .. Path'Last), 0));
      loop
         pragma Loop_Variant (Decreases => Here.X + Here.Y);
         pragma
           Loop_Invariant (Here.X <= Finish.X and then Here.Y <= Finish.Y);
         pragma
           Loop_Invariant (First in Here.X + Here.Y + 1 .. Path'Length + 1);
         pragma
           Loop_Invariant
             (Follows
                (A,
                 B,
                 Weights,
                 Here,
                 Finish,
                 Path (First .. Path'Last),
                 Value - Best_End (A, B, Here, Method, Weights)));
         declare
            D : constant Direction := T (Here.X) (Here.Y);
         begin
            pragma
              Assert (Row_Tight (A, B, Method, Weights, Here.X, T (Here.X)));
            pragma Assert (Tight (A, B, Here, Method, Weights, D));
            exit when D = Restart;
            Prepend
              (A, B, Method, Weights, Finish, Here, Value, D, Path, First);
            Here := Before (Here, D);
         end;
      end loop;
      Item := (Here, Finish, Value, First);
   end Align;
end Sequence_Diffs.Alignments;
