with Edit_Grid;          use Edit_Grid;
with SPARK.Big_Integers; use SPARK.Big_Integers;
with Sequence_Diffs.Distances.Correspondence;

generic
   with package D is new Sequence_Diffs (<>);
   with package Costs is new D.Distances (<>);
   with package Cuts is new Costs.Correspondence (<>);
package Grid_Bridge with SPARK_Mode, Always_Terminates is
   use D;
   use type D.Symbol;

   function Represents (A, B : Sequence; G : Grid) return Boolean
   is (Rows.Length (G.Data) = To_Big_Integer (A'Length)
       and then G.Columns = To_Big_Integer (B'Length)
       and then (for all I in 1 .. A'Length =>
                   (for all J in 1 .. B'Length =>
                      Equal_At (G, To_Big_Integer (I), To_Big_Integer (J))
                      = (A (A'First + (I - 1)) = B (B'First + (J - 1))))))
   with Ghost => Static;

   function Encode (A, B : Sequence) return Grid
   with Ghost => Static, Post => Represents (A, B, Encode'Result);

   procedure Lemma_Optimum (A, B : Sequence; I, J : Count)
   with
     Ghost              => Static,
     Pre                =>
       Costs.In_Range (A, B) and then I <= A'Length and then J <= B'Length,
     Post               =>
       Optimum (Encode (A, B), To_Big_Integer (I), To_Big_Integer (J))
       = To_Big_Integer (Costs.Optimum (A, B, I, J, Costs.Insert_Delete)),
     Subprogram_Variant => (Decreases => I + J);

   procedure Lemma_Remaining (A, B : Sequence; I, J : Count)
   with
     Ghost              => Static,
     Pre                =>
       Costs.In_Range (A, B) and then I <= A'Length and then J <= B'Length,
     Post               =>
       Remaining (Encode (A, B), To_Big_Integer (I), To_Big_Integer (J))
       = To_Big_Integer (Cuts.Remaining (A, B, I, J)),
     Subprogram_Variant => (Increases => I + J);

   --  Analyze compares each eligible crossing with a row minimum.
   procedure Lemma_Crossing (A, B : Sequence; X, J : Count; Keep : Boolean)
   with
     Ghost => Static,
     Pre   => Cuts.Eligible (A, B, X, J, False),
     Post  =>
       (declare
          G : constant Grid := Encode (A, B);
          U : constant Big_Natural := To_Big_Integer (X);
          V : constant Big_Natural := To_Big_Integer (J);
        begin
          Cuts.Eligible (A, B, X, J, Keep) = Eligible (G, U, V, Keep)
          and then (if Cuts.Eligible (A, B, X, J, Keep)
                    then
                      To_Big_Integer (Cuts.Through (A, B, X, J, Keep))
                      = Through (G, U, V, Keep)));

   --  The same two flags describe both a row and a cell of the full table.
   procedure Lemma_Exact
     (A, B : Sequence; X, J : Count; Distance : Natural; C : Cuts.Crossing)
   with
     Ghost => Static,
     Pre   => Cuts.Eligible (A, B, X, J, False),
     Post  =>
       (declare
          U    : constant Big_Natural := To_Big_Integer (X);
          V    : constant Big_Natural := To_Big_Integer (J);
          Cost : constant Big_Natural := To_Big_Integer (Distance);
        begin
          Cuts.Exact (A, B, X, J, Distance, C)
          = ((C.Delete = Flag (Encode (A, B), U, V, Cost, False))
             and (C.Keep = Flag (Encode (A, B), U, V, Cost, True))));
end Grid_Bridge;
