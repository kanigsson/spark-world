package Geometry.Hulls
  with SPARK_Mode
is
   type Chain_Side is (Lower, Upper);

   --  A linear projection inducing lexicographic order on grid points.
   --  The upper chain is traversed in the opposite direction.
   function Position (P : Point; Side : Chain_Side) return Wide
   is (declare
         K : constant Wide :=
           (Wide (P.X) + 2**31) * 2**32 + Wide (P.Y) + 2**31;
       begin
         (if Side = Lower then K else 2**64 - 1 - K));

   function Supports (A, B, Q : Point; Side : Chain_Side) return Boolean
   is (Twice_Area (A, B, Q) > 0
       or else (Twice_Area (A, B, Q) = 0
                and then Position (Q, Side) <= Position (B, Side)));

   function Is_Envelope
     (P, Chain : Point_Array; Side : Chain_Side) return Boolean
   is ((if P'Length = 0 then Chain'Length = 0 else Chain'Length > 0)
       and then (for all V of Chain => (for some Q of P => V = Q))
       and then (for all Q of P =>
                   Position (Chain (Chain'First), Side) <= Position (Q, Side)
                   and Position (Q, Side)
                       <= Position (Chain (Chain'Last), Side))
       and then (for all I in Chain'Range =>
                   (if I /= Chain'Last
                    then
                      Position (Chain (I), Side)
                      < Position (Chain (I + 1), Side)
                      and then (for all Q of P =>
                                  Supports
                                    (Chain (I), Chain (I + 1), Q, Side)))))
   with Ghost;

   function Envelope (P : Point_Array; Side : Chain_Side) return Point_Array
   with Post => Is_Envelope (P, Envelope'Result, Side);

   function Reference_Envelope
     (P : Point_Array; Side : Chain_Side) return Point_Array
   with Post => Is_Envelope (P, Reference_Envelope'Result, Side);

   type Boundary (Lower_Count, Upper_Count : Natural) is record
      Lower_Chain : Point_Array (1 .. Lower_Count);
      Upper_Chain : Point_Array (1 .. Upper_Count);
   end record;
   function Convex_Hull (P : Point_Array) return Boundary
   with
     Post =>
       Is_Envelope (P, Convex_Hull'Result.Lower_Chain, Lower)
       and then Is_Envelope (P, Convex_Hull'Result.Upper_Chain, Upper);
end Geometry.Hulls;
