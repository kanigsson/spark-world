package body Auth_Paths
  with SPARK_Mode
is
   function Text (D : Destination) return String
   is (D.Data (1 .. D.Last));

   function Validated (S : String) return Destination is
      D : Destination := Root;
   begin
      if Safe (S) then
         D.Last := S'Length;
         D.Data (1 .. D.Last) := S;
      end if;
      return D;
   end Validated;
end Auth_Paths;
