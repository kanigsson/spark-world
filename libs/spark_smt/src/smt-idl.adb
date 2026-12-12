package body SMT.IDL
  with SPARK_Mode
is
   function Negative_Cycle
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; Edges : Path)
      return Boolean
   is
      S : Long_Long_Integer := 0;
   begin
      if not Walk (Atoms, Model, Edges)
        or else (for some E of Edges => not Fixed (E))
        or else Select_Edge (Atoms (Edges (1)), Model (Edges (1))).X
                /= Select_Edge
                     (Atoms (Edges (Edges'Last)), Model (Edges (Edges'Last)))
                     .Y
      then
         return False;
      end if;
      for K in Edges'Range loop
         S := S + Select_Edge (Atoms (Edges (K)), Model (Edges (K))).Bound;
         pragma Loop_Invariant (S = Sum (Atoms, Model, Edges, K));
      end loop;
      return S < 0;
   end Negative_Cycle;

   procedure Refute
     (Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Edges        : Path;
      Candidate    : Integers)
   is
      Start : constant Positive :=
        Select_Edge (Atoms (Edges (1)), Model (Edges (1))).X;
   begin
      if Realizes (Atoms, Fixed, Model, Candidate) then
         for K in Edges'Range loop
            pragma
              Assert
                (declare
                     I : constant Positive := Edges (K);
                     E : constant Atom := Select_Edge (Atoms (I), Model (I));
                   begin
                     Candidate (E.X) - Candidate (E.Y)
                     <= Conversion.To_Big_Integer (E.Bound));

            pragma
              Loop_Invariant
                (Candidate (Start)
                   - Candidate
                       (Select_Edge (Atoms (Edges (K)), Model (Edges (K))).Y)
                   <= Conversion.To_Big_Integer
                        (Sum (Atoms, Model, Edges, K)));
         end loop;
         pragma Assert (False);
      end if;
   end Refute;
end SMT.IDL;
