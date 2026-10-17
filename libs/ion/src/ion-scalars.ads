package Ion.Scalars
  with SPARK_Mode
is
   type Timestamp is record
      Offset         : Integer range -1439 .. 1439 := 0;
      Unknown_Offset : Boolean := True;
      Year           : Positive range 1 .. 9999 := 1;
      Month          : Positive range 1 .. 12 := 1;
      Day            : Positive range 1 .. 31 := 1;
      Hour           : Natural range 0 .. 23 := 0;
      Minute         : Natural range 0 .. 59 := 0;
      Second         : Natural range 0 .. 59 := 0;
      Precision      : Natural range 0 .. 5 := 0;
      Fraction_Pos   : Natural := 0;
      Fraction_Scale : Natural := 0;
   end record;
   function Days (Year, Month : Positive) return Positive
   with Pre => Year <= 9999 and Month <= 12, Post => Days'Result in 28 .. 31;
   procedure Read_Timestamp
     (Data : String; Item : out Timestamp; Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Post   => Item.Fraction_Pos <= Data'Length;
   procedure Validate
     (Value_Kind : Kind;
      Data       : String;
      Negative   : Boolean;
      Status     : out Status_Type)
   with Global => null, Always_Terminates;
   --  End of a raw VarInt; deliberately does not narrow the magnitude.
   procedure Skip_Var
     (Data : String; Pos : in out Natural; Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Pos <= Data'Length,
     Post   => Pos <= Data'Length and Pos >= Pos'Old;
end Ion.Scalars;
