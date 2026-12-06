private package VCDIFF.Default_Table
  with SPARK_Mode, Always_Terminates
is
   procedure Decode
     (Source, W : String;
      Target    : in out String;
      Used      : in out Natural;
      Width     : out Natural;
      Result    : out Status)
   with
     Pre  =>
       Image_OK (Source)
       and Safe (W)
       and Safe (Target)
       and Used <= Target'Length,
     Post =>
       Used in Used'Old .. Target'Length
       and then (if Result = Success
                 then Width in 1 .. W'Length
                 else Used = Used'Old);
end VCDIFF.Default_Table;
