package SAT.DIMACS
  with SPARK_Mode, Always_Terminates
is
   type Parse_Status is (Success, Invalid_Input, Capacity_Exceeded);

   --  Replay the grammar over Text. Check the header, the outcome at
   --  the stopping token, and the destination of each preceding token.
   function Describes
     (Text                                   : String;
      Literals                               : Literal_Array;
      Ends                                   : End_Array;
      Variables, Literal_Count, Clause_Count : Natural;
      Status                                 : Parse_Status) return Boolean
   with
     Ghost,
     Pre =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and Literals'First = 1
       and Ends'First = 1
       and Literals'Last >= 0
       and Ends'Last >= 0;

   --  One input integer requires at least two bytes including its
   --  separator, except at EOF. Each buffer may thus be sized to
   --  Text'Length / 2 + 1, capped at Max_Literals or Max_Clauses.
   --  Use the returned counts to slice the buffers on success.
   procedure Parse
     (Text                                   : String;
      Literals                               : out Literal_Array;
      Ends                                   : out End_Array;
      Variables, Literal_Count, Clause_Count : out Natural;
      Status                                 : out Parse_Status)
   with
     Pre  =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and Literals'First = 1
       and Ends'First = 1
       and Literals'Last >= 0
       and Ends'Last >= 0,
     Post =>
       Literal_Count <= Literals'Last
       and then Clause_Count <= Ends'Last
       and then (if Status = Success
                 then
                   Valid
                     (Variables,
                      Literals (1 .. Literal_Count),
                      Ends (1 .. Clause_Count)))
       and then Describes
                  (Text,
                   Literals,
                   Ends,
                   Variables,
                   Literal_Count,
                   Clause_Count,
                   Status);
end SAT.DIMACS;
