with Command_Options; use Command_Options;

--  Proof client for an entire scan. Record each operand's original token
--  number at its output ordinal, including repeated identical strings.

procedure Option_Order
  (Options   : Option_Array;
   Arguments : Text_Array;
   Policy    : Unknown_Short_Policy)
with SPARK_Mode, Ghost => Static, Always_Terminates
is
   State     : Cursor;
   Positions : array (1 .. Arguments'Length) of Natural := [others => 0];
begin
   while State.Consumed < Arguments'Length loop
      pragma Loop_Variant (Increases => State.Consumed);
      pragma Loop_Invariant (State.Operands <= State.Consumed);
      pragma
        Loop_Invariant
          (for all I in 1 .. State.Operands =>
             Positions (I) in 1 .. State.Consumed
             and then (if I > 1 then Positions (I - 1) < Positions (I)));
      declare
         Token : constant Text := Arguments (Arguments'First + State.Consumed);
         Item  : constant Decision :=
           Step (Options, Image (Token), State, Arguments'Length, Policy);
      begin
         if State.End_Options then
            pragma Assert (Item.Kind = Operand and Item.After.End_Options);
         end if;
         if Item.Kind = Operand then
            Positions (Item.After.Operands) := State.Consumed + 1;
         end if;
         State := Item.After;
      end;
   end loop;
   pragma Assert (State.Consumed = Arguments'Length);
   pragma
     Assert
       (for all I in 2 .. State.Operands => Positions (I - 1) < Positions (I));
end Option_Order;
