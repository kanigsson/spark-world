with Command_Choices; use Command_Choices;
with Command_Options; use Command_Options;
with Test_Checks;     use Test_Checks;

procedure Option_Tests is
   Options   : constant Option_Array (5 .. 7) :=
     [(Long_Name => T ("all"), Short_Name => 'a', others => <>),
      (Long_Name  => T ("output"),
       Short_Name => 'o',
       Value_Name => T ("FILE"),
       others     => <>),
      (Long_Name => T ("again"), Short_Name => 'a', others => <>)];
   Arguments : constant Text_Array :=
     [T ("left"),
      T ("-a"),
      T ("--output"),
      T ("--"),
      T ("--all"),
      T ("middle"),
      T ("--"),
      T ("--output"),
      T ("--"),
      T ("right")];
   State     : Cursor;
   Edge      : constant String (Positive'Last - 1 .. Positive'Last) := "-o";

   procedure Expect (Kind : Item_Kind; Index : Natural; After : Cursor) is
      Item : constant Decision :=
        Step
          (Options,
           Image (Arguments (State.Consumed + 1)),
           State,
           Arguments'Length);
   begin
      Check (Item = (Kind, Index, After));
      State := Item.After;
   end Expect;
begin
   Start ("Argument scanning");
   Check (Find (Options, "-a") = 5);
   Check (Find (Options, "--again") = 7);
   Check (Find (Options (6 .. 5), "--all") = 0);
   Check (Step (Options, "-aa", State, 1).Kind = Unknown);
   Check (Step (Options, "-aa", State, 1, As_Operand).Kind = Operand);
   Check (Step (Options, "--bad", State, 1, As_Operand).Kind = Unknown);
   Check (Step (Options, "-", State, 1).Kind = Operand);
   Check (Step (Options, "", State, 1).Kind = Operand);
   Check (Step (Options, "--output=x", State, 1).Kind = Unknown);
   Check (Step (Options, Edge, State, 1) = (Missing_Value, 6, (1, 0, False)));
   Check (Step (Options, "--output", State, 1).Kind = Missing_Value);
   Check
     (Step
        (Options,
         "x",
         (Natural'Last - 1, Natural'Last - 1, False),
         Natural'Last)
        .After
        .Operands
      = Natural'Last);

   Expect (Operand, 0, (1, 1, False));
   Expect (Switch, 5, (2, 1, False));
   Expect (Switch, 6, (4, 1, False));
   Expect (Switch, 5, (5, 1, False));
   Expect (Operand, 0, (6, 2, False));
   Expect (Separator, 0, (7, 2, True));
   Expect (Operand, 0, (8, 3, True));
   Expect (Operand, 0, (9, 4, True));
   Expect (Operand, 0, (10, 5, True));
   for X in Choice loop
      Check (Value (Image (X)) = X);
      Check ((not (not X)) = X);
      Check (Resolve (X, False) = (X = Always));
      Check (Resolve (X, True) = (X /= Never));
      for Y in Choice loop
         Check
           ((X and Y)
            = (if X = Never or Y = Never
               then Never
               elsif X = Always and Y = Always
               then Always
               else Auto));
         Check
           ((X or Y)
            = (if X = Always or Y = Always
               then Always
               elsif X = Never and Y = Never
               then Never
               else Auto));
      end loop;
   end loop;
   Check (not Valid ("") and not Valid ("AUTO") and not Valid ("always "));
   Report;
end Option_Tests;
