with Gates;

package Switches
  with SPARK_Mode
is
   function Output (Ready, Blocked, Input : Boolean) return Boolean
   is (Gates.Choose (Ready and then not Blocked, Input, False));

   procedure Lemma_Open (Ready, Blocked, Input : Boolean)
   with
     Ghost,
     Global => null,
     Pre    => Ready and not Blocked,
     Post   => Output (Ready, Blocked, Input) = Input;
end Switches;
