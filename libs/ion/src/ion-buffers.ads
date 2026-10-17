package Ion.Buffers
  with SPARK_Mode
is
   procedure Append
     (Buffer : in out String;
      Used   : in out Natural;
      Item   : String;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Used <= Buffer'Length,
     Post   => Used <= Buffer'Length and Used >= Used'Old;
   procedure Put
     (Buffer : in out String;
      Used   : in out Natural;
      Item   : Character;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Used <= Buffer'Length,
     Post   => Used <= Buffer'Length and Used >= Used'Old;
end Ion.Buffers;
