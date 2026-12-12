package body SMT.IDL.Relaxation
  with SPARK_Mode
is
   procedure Step
     (A    : Atom_Array;
      F, M : SAT.Assignment;
      Pass : Positive;
      Prev : State;
      Next : out State;
      Last : out Natural)
   is
      function Ready return Boolean
      is (Invariant (A, F, M, Prev, Pass - 1)
          and then Pass <= Prev'Last
          and then Next'First = 1
          and then Next'Last = Prev'Last)
      with Ghost;

      function Updated (V : Positive) return Boolean
      is (Next (V) = Prev (V)
          or else (Next (V).Changed = Pass
                   and then Next (V).Cost < Prev (V).Cost
                   and then Next (V).Via in A'Range
                   and then F (Next (V).Via)
                   and then (declare
                               E : constant Atom :=
                                 Select_Edge
                                   (A (Next (V).Via), M (Next (V).Via));
                             begin
                               E.X = V
                               and then Next (V).Cost
                                        = Prev (E.Y).Cost + E.Bound)))
      with Ghost, Pre => Ready and then V in Next'Range;

      procedure Link (V : Positive)
      with
        Ghost,
        Pre  =>
          Ready
          and then V in Next'Range
          and then (for all X in Next'Range => Updated (X)),
        Post =>
          Linked (A, F, M, Next, V)
          and then Next (V).Changed <= Pass
          and then Next (V).Cost
                   >= -2**51 - Long_Long_Integer (Pass) * Magnitude
      is
      begin
         pragma Assert (Updated (V));
         pragma Assert (Linked (A, F, M, Prev, V));
         if Next (V).Changed > 0 then
            declare
               I : constant Positive := Next (V).Via;
               E : constant Atom := Select_Edge (A (I), M (I));
            begin
               pragma Assert (Updated (E.Y));
               pragma Assert (Next (E.Y).Changed >= Prev (E.Y).Changed);
               if Next (V).Changed = Pass then
                  pragma Assert (not Settled (E, Prev));
                  pragma Assert (Prev (E.Y).Changed = Pass - 1);
               end if;
            end;
         end if;
      end Link;
      procedure Frontier (I : Positive; Last : Natural)
      with
        Ghost,
        Pre  =>
          Ready
          and then I in A'Range
          and then F (I)
          and then (for all V in Next'Range => Updated (V))
          and then (declare
                      E : constant Atom := Select_Edge (A (I), M (I));
                    begin
                      Next (E.X).Cost <= Prev (E.Y).Cost + E.Bound)
          and then (if Last = 0 then Next = Prev),
        Post =>
          (if Last = 0
             or else Next (Select_Edge (A (I), M (I)).Y).Changed < Pass
           then Settled (Select_Edge (A (I), M (I)), Next))
      is
         E : constant Atom := Select_Edge (A (I), M (I));
      begin
         pragma Assert (Updated (E.Y));
      end Frontier;
   begin
      Next := Prev;
      Last := 0;
      for I in A'Range loop
         pragma Loop_Invariant (for all V in Next'Range => Updated (V));
         pragma
           Loop_Invariant
             (if Last = 0
                then Next = Prev
                else Last in Next'Range and then Next (Last).Changed = Pass);
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                (if F (J)
                 then
                   Next (Select_Edge (A (J), M (J)).X).Cost
                   <= Prev (Select_Edge (A (J), M (J)).Y).Cost
                      + Select_Edge (A (J), M (J)).Bound));
         if F (I) then
            declare
               E    : constant Atom := Select_Edge (A (I), M (I));
               Cost : constant Long_Long_Integer := Prev (E.Y).Cost + E.Bound;
            begin
               if Cost < Next (E.X).Cost then
                  Next (E.X) := (Cost, Pass, I);
                  Last := E.X;
               end if;
            end;
         end if;
      end loop;
      for I in A'Range loop
         if F (I) then
            Frontier (I, Last);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if F (J)
                   and then (Last = 0
                             or else Next (Select_Edge (A (J), M (J)).Y)
                                       .Changed
                                     < Pass)
                 then Settled (Select_Edge (A (J), M (J)), Next)));
      end loop;
      for V in Next'Range loop
         Link (V);
         pragma
           Loop_Invariant
             (for all X in 1 .. V =>
                Linked (A, F, M, Next, X)
                and then Next (X).Changed <= Pass
                and then Next (X).Cost
                         >= -2**51 - Long_Long_Integer (Pass) * Magnitude);
      end loop;
   end Step;
end SMT.IDL.Relaxation;
