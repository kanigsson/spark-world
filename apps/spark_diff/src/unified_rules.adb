package body Unified_Rules
  with SPARK_Mode
is
   function Based (S : String) return String is
      R : constant String (1 .. S'Length) := S;
   begin
      return R;
   end Based;
end Unified_Rules;
