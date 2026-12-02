package body BWT_Induced.Suffixes.Fast.Scans
  with SPARK_Mode
is
   procedure Read_Forward
     (A : S.Insertions; W : Images; SA : Slots; Time : Positive) is
   begin
      null;
   end Read_Forward;

   procedure Advance_Forward
     (A             : S.Insertions;
      W             : Images;
      Before, After : Slots;
      Time, Target  : Natural) is
   begin
      if Time > 0 then
         Read_Forward (A, W, Before, Time);
      end if;
      for R in A'Range loop
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                After (J) = During_Forward (A (J), W (J), J, Time + 1));
      end loop;
   end Advance_Forward;

   procedure Reverse_Scan (A : S.Insertions; W : Images; SA : Slots) is
   begin
      null;
   end Reverse_Scan;

   procedure Read_Backward
     (A : S.Insertions; W : Images; SA : Slots; Time : Positive) is
   begin
      null;
   end Read_Backward;

   procedure Advance_Backward
     (A             : S.Insertions;
      W             : Images;
      Before, After : Slots;
      Time          : Positive;
      Target        : Natural) is
   begin
      for R in A'Range loop
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if J >= Time
                 then After (J) = W (J).Position
                 elsif A (J).Forward or else A (J).Source >= Time
                 then After (J) = W (J).Backward));
      end loop;
   end Advance_Backward;
end BWT_Induced.Suffixes.Fast.Scans;
