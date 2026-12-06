with Suffixes.Arrays;

private package VCDIFF.Matching
  with SPARK_Mode, Always_Terminates
is
   Anchor : constant := 16;
   type Match is record
      Length : Natural := 0;
      Offset : Natural range 0 .. Max_Data := 0;
   end record;
   --  Index the source once. An exact anchor ending at Last selects a
   --  candidate which we extend leftward while the bytes agree.
   function Ending_At
     (Source, Target : String; SA : Suffixes.Arrays.Positions; Last : Positive)
      return Match
   with
     Pre  =>
       Image_OK (Source)
       and Source'First = 1
       and Image_OK (Target)
       and Last in Target'Range
       and SA'First = 1
       and (SA'Length = 0 or SA'Length = Source'Length)
       and (for all P of SA => P in Source'Range),
     Post =>
       (if Ending_At'Result.Length /= 0
        then
          Ending_At'Result.Length in Anchor .. Last - Target'First + 1
          and then Ending_At'Result.Offset
                   <= Source'Length - Ending_At'Result.Length
          and then Source
                     (1
                      + Ending_At'Result.Offset
                      .. Ending_At'Result.Offset + Ending_At'Result.Length)
                   = Target (Last - Ending_At'Result.Length + 1 .. Last));
end VCDIFF.Matching;
