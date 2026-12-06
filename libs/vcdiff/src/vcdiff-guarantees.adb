package body VCDIFF.Guarantees
  with SPARK_Mode
is
   procedure Round_Trip
     (Source, Target : String; Patch, Restored : in out String)
   is
      First  : Positive;
      Used   : Natural;
      Result : Status;
   begin
      Make_Patch (Source, Target, Patch, First);
      Apply (Source, Patch (First .. Patch'Last), Restored, Used, Result);
      pragma Assert (Result = Success and Used = Target'Length);
   end Round_Trip;
end VCDIFF.Guarantees;
