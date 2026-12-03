function Geometry.Pairs.Measure_Build (P : Point_Array) return Positive is
   O, R : Indices (P'Range);
   T    : Box_Array (P'Range);
begin
   Prepare (P, O, R, T);
   return O (O'First);
end Geometry.Pairs.Measure_Build;
