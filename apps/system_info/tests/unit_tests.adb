with Ion;            use Ion;
with Ion.Builders;
with System_Records; use System_Records;
with Test_Checks;    use Test_Checks;

procedure Unit_Tests is
   use type Word;
   Status : Status_Type;
   Number : Word;
   Item   : Process_Info;
   Data   : constant String :=
     "123 (a)b (c) S 7 0 0 -1 -1 18446744073709551615 0 0 0 0 11 13 -2 -3 20 -5 2 0 99 409600 7";
   Buffer : String (11 .. 16394) := [others => ' '];
   P      : Builders.State;
begin
   Start ("system information core");
   Unsigned ("0", Number, Status);
   Check (Status = OK and Number = 0, "zero");
   Unsigned ("18446744073709551615", Number, Status);
   Check (Status = OK and Number = Word'Last, "full unsigned counter range");
   Unsigned ("18446744073709551616", Number, Status);
   Check (Status = Invalid_Data, "overflow rejected");
   Unsigned ("-1", Number, Status);
   Check (Status = Invalid_Data, "negative counter rejected");
   Unsigned ("", Number, Status);
   Check (Status = Invalid_Data, "missing counter rejected");
   Parse_Stat (Data, Item, Status);
   Check
     (Status = OK and Item.PID = 123 and Item.PPID = 7 and Item.State = 'S',
      "IDs and state");
   Check
     (Slice (Data, Item.Name_First, Item.Name_Length) = "a)b (c",
      "parentheses delimit name");
   Check
     (Item.User_Ticks = 11
      and Item.System_Ticks = 13
      and Item.Threads = 2
      and Item.Start_Ticks = 99,
      "counter positions");
   Check
     (Item.Virtual_Bytes = 409600 and Item.Resident_Pages = 7,
      "memory positions");
   declare
      Shifted : constant String (21 .. 20 + Data'Length) := Data;
   begin
      Parse_Stat (Shifted, Item, Status);
      Check
        (Status = OK and Item.PID = 123 and Fits (Item, Shifted'Length),
         "non-one-based input");
   end;
   for Length in 0 .. 5 loop
      Parse_Stat (Data (Data'First .. Data'First + Length - 1), Item, Status);
      Check (Status = Invalid_Data and Fits (Item, Length), "truncated input");
   end loop;
   Parse_Stat ("123 no parentheses", Item, Status);
   Check (Status = Invalid_Data, "missing name rejected");
   Parse_Stat (Data, Item, Status);
   Encode_Process
     (Data, Item, 4096, True, 1000, False, False, "", Buffer, P, Status);
   Check (Status = OK and P.Depth = 0 and P.Used > 0, "encode parsed process");
   P := (others => <>);
   Status := OK;
   Encode_Process
     (Data, Item, 0, False, 0, False, False, "", Buffer, P, Status);
   Check
     (Status = Resource_Limit and P.Used = 0, "invalid page size is atomic");
   P := (others => <>);
   Status := OK;
   Item.Resident_Pages := Word'Last;
   Encode_Process
     (Data, Item, 4096, False, 0, False, False, "", Buffer, P, Status);
   Check
     (Status = Resource_Limit and P.Used = 0,
      "resident byte overflow rejected");
   Parse_Stat (Data, Item, Status);
   P := (others => <>);
   Encode_Process
     (Data,
      Item,
      4096,
      False,
      0,
      True,
      True,
      "a" & Character'Val (0) & Character'Val (0) & "tail",
      Buffer,
      P,
      Status);
   Check
     (Status = OK and P.Depth = 0, "empty and unterminated final arguments");
   P := (others => <>);
   Status := OK;
   Encode_Process
     (Data,
      Item,
      4096,
      False,
      0,
      True,
      True,
      String'(1 .. Max_Arguments + 1 => Character'Val (0)),
      Buffer,
      P,
      Status);
   Check
     (Status = Resource_Limit and Builders.Valid (P, Buffer'Length),
      "argument count limit");
   P := (others => <>);
   Status := OK;
   Encode_Environment ("X", "", False, Buffer, P, Status);
   Check (Status = OK and P.Depth = 0, "empty environment value");
   P := (others => <>);
   Status := OK;
   Encode_Environment ("X", [Character'Val (255)], False, Buffer, P, Status);
   Check
     (Status = Invalid_Data and P.Used = 0,
      "text mode rejects invalid UTF-8 atomically");
   P := (others => <>);
   Status := OK;
   Encode_Environment
     ([Character'Val (255)], [Character'Val (254)], True, Buffer, P, Status);
   Check (Status = OK and P.Depth = 0, "raw mode preserves arbitrary bytes");
   for M in Mode loop
      P := (others => <>);
      Status := OK;
      Describe (M, Buffer, P, Status);
      Check
        (Status = OK and P.Depth = 0, "all argument-dependent type contracts");
   end loop;
   for Size in 0 .. 32 loop
      declare
         Tiny : String (1 .. Size) := [others => ' '];
      begin
         P := (others => <>);
         Status := OK;
         Encode_Environment
           ("long_variable_name",
            "long_variable_value",
            False,
            Tiny,
            P,
            Status);
         Check
           (Status = Resource_Limit and Builders.Valid (P, Tiny'Length),
            "bounded encoding buffer");
      end;
   end loop;
   Report;
end Unit_Tests;
