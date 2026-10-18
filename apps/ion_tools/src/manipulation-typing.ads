package Manipulation.Typing
  with SPARK_Mode
is
   procedure Infer
     (P           : in out Program;
      A           : in out Stream_Types.Arena;
      Status      : in out Ion.Status_Type;
      Accumulator : Stream_Types.Type_ID := 0)
   with Global => null, Always_Terminates;
end Manipulation.Typing;
