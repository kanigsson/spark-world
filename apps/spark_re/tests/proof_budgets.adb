package body Proof_Budgets
  with SPARK_Mode
is
   function Nodes return Positive is
   begin
      return 512;
   end Nodes;

   function States return Positive is
   begin
      return 4_096;
   end States;
end Proof_Budgets;
