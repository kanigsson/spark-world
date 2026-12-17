with Copies;       use Copies;
with Copy_Clients; use Copy_Clients;
with Test_Checks;  use Test_Checks;

procedure Check_Copies is
   procedure Exercise (Initial : String; First : Positive; S : String) is
      Original : constant Buffer := Create (Initial);
      B        : Buffer := Original;
      Expected : String := Initial;
      Result   : Character;
   begin
      for J in S'Range loop
         Expected (First + (J - S'First)) := S (J);
      end loop;

      Copy (B, First, S);
      Check (Length (B) = Initial'Length);
      for K in Initial'Range loop
         Check (Element (B, K) = Expected (K));
      end loop;

      for K in Initial'Range loop
         B := Original;
         if K in First .. First - 1 + S'Length then
            Read_Back (B, First, S, K, Result);
            Check (Result = Expected (K));
         else
            Preserve (B, First, S, K);
            Check (Element (B, K) = Initial (K));
         end if;
      end loop;
   end Exercise;

   Text   : constant String := "abcdefgh";
   Source : constant String (41 .. 48) := "12345678";
   High   : constant String (Positive'Last - 2 .. Positive'Last) := "XYZ";
   Full   : constant String (1 .. 100) := [others => '.'];
begin
   Start ("range copies");
   for N in 0 .. Text'Length loop
      for First in 1 .. N + 1 loop
         for Count in 0 .. N + 1 - First loop
            Exercise (Text (1 .. N), First, Source (41 .. 40 + Count));
         end loop;
      end loop;
   end loop;
   Exercise (Text, 1, High (High'Last .. High'Last));
   Exercise (Text, 3, High);
   Exercise (Full, 98, High);
   Exercise (Full, 101, High (High'Last .. High'Last - 1));
   Exercise (Full, 1, [1 .. 100 => 'x']);
   Report;
end Check_Copies;
