with BWT_Induced.Byte_Cycles;
with BWT_Induced.Emission;
with BWT_Induced.Factors;
with BWT.Bijective;

private package BWT_Induced.Byte_Cycle_Proofs
  with SPARK_Mode, Ghost
is
   procedure Compare (S : String; A, B : BWT.Rotation; Size : Natural)
   with
     Pre                =>
       BWT.Supported (S)
       and then BWT.Valid (A, S'Length)
       and then BWT.Valid (B, S'Length)
       and then Size <= 4 * BWT.Max_Length,
     Post               =>
       Byte_Cycles.Equal_Prefix (S, A, B, Size)
       = BWT.Equal_Prefix (S, A, B, Size)
       and then Byte_Cycles.LE (S, A, B, Size) = BWT.LE (S, A, B, Size),
     Subprogram_Variant => (Decreases => Size);

   procedure Key_Model (S : String; A, B : BWT.Rotation)
   with
     Pre  =>
       BWT.Supported (S)
       and then BWT.Valid (A, S'Length)
       and then BWT.Valid (B, S'Length),
     Post =>
       Byte_Cycles.Key_LE (S, A, B) = BWT.Key_LE (S, A, B, BWT.Later_First);

   procedure Factor_Model (S : String; Ends : Numbers)
   with
     Pre  =>
       BWT.Supported (S)
       and then Factors.Shape (Ends)
       and then Factors.Matches (Ends, BWT.Bijective.Factor_Rotations (S)),
     Post => Byte_Cycles.Factorization (S, Factors.Rows_Of (Ends));

   procedure Order_Model (S : String; Ends, SA : Numbers)
   with
     Pre  =>
       BWT.Supported (S)
       and then Factors.Shape (Ends)
       and then Factors.Matches (Ends, BWT.Bijective.Factor_Rotations (S))
       and then Byte_Cycles.Ordered (S, Factors.Rows_Of (Ends), SA),
     Post => Emission.Ordered (S, SA);
end BWT_Induced.Byte_Cycle_Proofs;
