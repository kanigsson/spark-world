package Host_IO.Process
  with
    SPARK_Mode,
    Abstract_State => (Context with External),
    Initializes    => null
is
   procedure Argument_Count (Count : out Natural)
   with Global => (Input => Context);

   --  Index zero selects the program name. Length is required capacity
   --  on No_Space and zero on other failures. Absence differs from "".
   procedure Argument
     (Index  : Natural;
      Buffer : in out String;
      Length : out Natural;
      Result : out Status)
   with
     Global => (Input => Context),
     Post   =>
       (case Result is
          when Ok                 => Length <= Buffer'Length,
          when No_Space           =>
            Length > Buffer'Length and then Buffer = Buffer'Old,
          when Missing | IO_Error => Length = 0 and then Buffer = Buffer'Old,
          when others             => False);

   function Valid_Key (Name : String) return Boolean
   is (Valid_Name (Name) and then (for all C of Name => C /= '='));

   procedure Variable
     (Name   : String;
      Buffer : in out String;
      Length : out Natural;
      Result : out Status)
   with
     Global => (Input => Context),
     Post   =>
       (Result = Invalid_Name) = (not Valid_Key (Name))
       and then (case Result is
                   when Ok                                =>
                     Length <= Buffer'Length,
                   when No_Space                          =>
                     Length > Buffer'Length and then Buffer = Buffer'Old,
                   when Missing | Invalid_Name | IO_Error =>
                     Length = 0 and then Buffer = Buffer'Old,
                   when others                            => False);

   subtype Exit_Code is Natural range 0 .. 255;
   procedure Set_Exit_Status (Code : Exit_Code)
   with Global => (In_Out => Context);
end Host_IO.Process;
