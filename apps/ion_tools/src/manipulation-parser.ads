package Manipulation.Parser
  with SPARK_Mode
is
   procedure Compile
     (Source : String;
      Mode   : Operation;
      P      : out Program;
      Status : out Ion.Status_Type)
   with Global => null, Always_Terminates, Pre => Source'Last < Positive'Last;
end Manipulation.Parser;
