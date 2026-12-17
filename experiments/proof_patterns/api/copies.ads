private with Vectors;

package Copies
  with SPARK_Mode, Pure, Always_Terminates
is
   type Buffer is private;

   function Length (B : Buffer) return Natural;

   function Element (B : Buffer; K : Positive) return Character
   with Pre => K <= Length (B);

   function Create (S : String) return Buffer
   with
     Pre  => S'First = 1 and S'Length <= 100,
     Post =>
       Length (Create'Result) = S'Length
       and then (for all K in S'Range => Element (Create'Result, K) = S (K));

   procedure Copy (B : in out Buffer; First : Positive; S : String)
   with
     Pre  =>
       First - 1 <= Length (B) and then S'Length <= Length (B) - (First - 1),
     Post =>
       Length (B) = Length (B'Old)
       and then (for all K in 1 .. Length (B'Old) =>
                   Element (B, K)
                   = (if K >= First and then K - First < S'Length
                      then S (S'First + (K - First))
                      else Element (B'Old, K)));
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");

   type Buffer is record
      V : Vectors.Vector;
   end record;

   function Length (B : Buffer) return Natural
   is (Vectors.Length (B.V));

   function Element (B : Buffer; K : Positive) return Character
   is (Vectors.Element (B.V, K));
end Copies;
