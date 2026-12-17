with Copies; use Copies;

package Copy_Clients
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure Read_Back
     (B      : in out Buffer;
      First  : Positive;
      S      : String;
      K      : Positive;
      Result : out Character)
   with
     Pre  =>
       First - 1 <= Length (B)
       and then S'Length <= Length (B) - (First - 1)
       and then K >= First
       and then K - First < S'Length,
     Post => Result = S (S'First + (K - First));

   procedure Preserve
     (B : in out Buffer; First : Positive; S : String; K : Positive)
   with
     Pre  =>
       First - 1 <= Length (B)
       and then S'Length <= Length (B) - (First - 1)
       and then K <= Length (B)
       and then (K < First or else K - First >= S'Length),
     Post => K <= Length (B) and then Element (B, K) = Element (B'Old, K);
end Copy_Clients;
