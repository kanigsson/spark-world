package body Fast_Strings.Paths
  with SPARK_Mode
is
   function One_Based (S : String) return String is
      R : constant String (1 .. S'Length) := S;
   begin
      return R;
   end One_Based;

   function Trim_End (Path : String) return String is
      Last : Integer := Path'Last;
   begin
      while Last > Path'First and then Path (Last) = '/' loop
         pragma Loop_Variant (Decreases => Last);
         pragma Loop_Invariant (Last in Path'Range);
         pragma
           Loop_Invariant
             (for all I in Path'Range => (if I > Last then Path (I) = '/'));
         Last := Last - 1;
      end loop;
      return Path (Path'First .. Last);
   end Trim_End;
end Fast_Strings.Paths;
