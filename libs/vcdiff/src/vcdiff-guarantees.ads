package VCDIFF.Guarantees
  with SPARK_Mode, Ghost, Always_Terminates
is
   procedure Round_Trip
     (Source, Target : String; Patch, Restored : in out String)
   with
     Pre  =>
       Image_OK (Source)
       and then Source'First = 1
       and then Image_OK (Target)
       and then Safe (Patch)
       and then Safe (Restored)
       and then Patch'Length >= Size_Bound (Target'Length)
       and then Restored'Length >= Target'Length,
     Post =>
       Restored (Restored'First .. Restored'First - 1 + Target'Length)
       = Target;
end VCDIFF.Guarantees;
