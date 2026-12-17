with Vectors;

package Copy_Models
  with SPARK_Mode, Pure, Ghost, Always_Terminates
is
   function Updated
     (Before : String; First : Positive; S : String) return String
   with
     Pre  =>
       Before'First = 1
       and then First - 1 <= Before'Length
       and then S'Length <= Before'Length - (First - 1),
     Post =>
       Updated'Result'First = 1
       and then Updated'Result'Length = Before'Length
       and then (for all K in Before'Range =>
                   Updated'Result (K)
                   = (if K >= First and then K - First < S'Length
                      then S (S'First + (K - First))
                      else Before (K)));

   procedure Equivalent
     (Before, After : Vectors.Vector; First : Positive; S : String)
   with
     Pre  =>
       First - 1 <= Vectors.Length (Before)
       and then S'Length <= Vectors.Length (Before) - (First - 1),
     Post =>
       (Vectors.Model (After) = Updated (Vectors.Model (Before), First, S))
       = (Vectors.Length (After) = Vectors.Length (Before)
          and then (for all K in 1 .. Vectors.Length (Before) =>
                      Vectors.Element (After, K)
                      = (if K >= First and then K - First < S'Length
                         then S (S'First + (K - First))
                         else Vectors.Element (Before, K))));
end Copy_Models;
