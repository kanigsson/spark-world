package body Sequence_Diffs.Distances.Correspondence.History
  with SPARK_Mode
is
   package body Steps is
      procedure Include_Row
        (Map       : Matrix;
         I         : Positive;
         Parents   : in out Positions;
         At_Origin : out Boolean)
      with
        Pre  => Parents'First = 1 and then Parents'Last in Count,
        Post =>
          At_Origin = Can_Start (Map, I, Parents'Last)
          and then (for all J in Parents'Range =>
                      Parents (J) = (Parents'Old (J) or Read (Map, I, J).Keep))
      is
         C : Crossing;
      begin
         At_Origin := Read (Map, I, 0).Delete;
         for J in Parents'Range loop
            C := Read (Map, I, J);
            At_Origin := At_Origin or C.Delete;
            Parents (J) := Parents (J) or C.Keep;
            pragma
              Loop_Invariant
                (At_Origin
                   = (for some K in 0 .. J => Read (Map, I, K).Delete));
            pragma
              Loop_Invariant
                (for all K in 1 .. J =>
                   Parents (K)
                   = (Parents'Loop_Entry (K) or Read (Map, I, K).Keep));
         end loop;
      end Include_Row;

      procedure Advance
        (Map        : Matrix;
         Active     : Positions;
         Parents    : out Positions;
         Introduced : out Boolean)
      is
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Can_Start);
         At_Origin : Boolean;
      begin
         Parents := [others => False];
         Introduced := False;
         for I in Active'Range loop
            pragma
              Loop_Invariant
                (Introduced
                   = (for some X in 1 .. I - 1 =>
                        Active (X) and then Can_Start (Map, X, Parents'Last)));
            pragma
              Loop_Invariant
                (for all J in Parents'Range =>
                   Parents (J)
                   = (for some X in 1 .. I - 1 =>
                        Active (X) and then Read (Map, X, J).Keep));
            if Active (I) then
               Include_Row (Map, I, Parents, At_Origin);
               Introduced := Introduced or At_Origin;
            end if;
         end loop;
      end Advance;
   end Steps;
end Sequence_Diffs.Distances.Correspondence.History;
