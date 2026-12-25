with Ada.Numerics.Big_Numbers.Big_Integers;
with Spark_Regpat.Paths; use Spark_Regpat.Paths;

private package Spark_Regpat.Order
  with SPARK_Mode, Ghost => Static, Preelaborate, Always_Terminates
is
   package Numbers renames Ada.Numerics.Big_Numbers.Big_Integers;
   use Numbers;

   --  A path has a decreasing natural rank. Binary choices need a
   --  stronger measure for the whole list of unfinished paths.
   function Rank (S : State) return Big_Natural;

   function Child (S : State; J : Jump) return State
   with
     Pre  => Progress (S, J),
     Post =>
       Identical (Child'Result, Updated (S, J))
       and Rank (Child'Result) < Rank (S);

   function Work (N : Big_Natural) return Big_Positive
   with Subprogram_Variant => (Decreases => N);
   procedure Split (Parent, Left, Right : Big_Natural)
   with
     Pre  => Left < Parent and Right < Parent,
     Post => Work (Left) + Work (Right) < Work (Parent);
end Spark_Regpat.Order;
