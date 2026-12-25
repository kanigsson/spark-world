pragma SPARK_Mode (On);
with Spark_Re;
with Proof_Budgets;

--  Ask GNATprove to analyze every body with symbolic generic arguments.

package Verify_Budgets is new
  Spark_Re
    (Max_Nodes  => Proof_Budgets.Nodes,
     Max_States => Proof_Budgets.States);
