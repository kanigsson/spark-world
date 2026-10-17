package Ion.Numbers
  with SPARK_Mode
is
   --  Bounded structural integers (lengths, SIDs, timestamp components).
   --  Value integers and decimal exponents use byte magnitudes instead.
   procedure Var_UInt
     (Data   : String;
      Pos    : in out Natural;
      Value  : out Natural;
      Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Pos <= Data'Length,
     Post   =>
       Pos <= Data'Length
       and then Pos >= Pos'Old
       and then (if Status = OK then Pos > Pos'Old);
   procedure Var_Int
     (Data     : String;
      Pos      : in out Natural;
      Value    : out Natural;
      Negative : out Boolean;
      Status   : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Pos <= Data'Length,
     Post   =>
       Pos <= Data'Length
       and then Pos >= Pos'Old
       and then (if Status = OK then Pos > Pos'Old);
   procedure UInt
     (Data : String; Value : out Natural; Status : out Status_Type)
   with Global => null, Always_Terminates;
   procedure Write_Var_UInt
     (Value  : Natural;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Used <= Buffer'Length,
     Post   => Used <= Buffer'Length and Used >= Used'Old;
   --  Exact decimal conversion of an arbitrarily long magnitude. Groups are
   --  bytes (8), VarUInt groups (7), or VarInt groups (first 6, then 7).
   procedure Image
     (Data         : String;
      Group_Bits   : Positive;
      Signed_First : Boolean;
      Buffer       : out String;
      Used         : out Natural;
      Status       : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Group_Bits in 7 .. 8,
     Post   => Used <= Buffer'Length;
   procedure Multiply
     (Decimal_Buffer : in out String;
      Used           : in out Natural;
      Factor         : Positive;
      Addend         : Natural;
      Status         : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Used <= Decimal_Buffer'Length and Factor <= 256 and Addend <= 255,
     Post   => Used <= Decimal_Buffer'Length;
end Ion.Numbers;
