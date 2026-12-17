package body Copy_Models
  with SPARK_Mode
is
   function Updated
     (Before : String; First : Positive; S : String) return String
   is
      Result : String := Before;
   begin
      Result (First .. First - 1 + S'Length) := S;
      return Result;
   end Updated;

   procedure Equivalent
     (Before, After : Vectors.Vector; First : Positive; S : String)
   is
      Expected : constant String := Updated (Vectors.Model (Before), First, S);
   begin
      -- Separate extensional equality from the definition of the update.
      pragma
        Assert
          ((Vectors.Model (After) = Expected)
             = (Vectors.Length (After) = Expected'Length
                and then (for all K in Expected'Range =>
                            Vectors.Element (After, K) = Expected (K))));
   end Equivalent;
end Copy_Models;
