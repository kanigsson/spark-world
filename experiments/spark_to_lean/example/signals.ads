package Signals
  with SPARK_Mode
is
   type Color is (Red, Amber, Green);

   type Signal is record
      Lamp    : Color;
      Enabled : Boolean;
   end record;

   function Display (S : Signal; Request : Color) return Signal
   is ((Enabled => S.Enabled, Lamp => (if S.Enabled then Request else Red)));

   procedure Lemma_Disabled (S : Signal; Request : Color)
   with
     Ghost,
     Global => null,
     Pre    => not S.Enabled,
     Post   => Display (S, Request) = (Red, False);
end Signals;
