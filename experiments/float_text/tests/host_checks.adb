with Float_Text;        use Float_Text;
with Float_Text.Codec;
with Float_Text.Exact;
with Float_Text.Native; use Float_Text.Native;
with Test_Checks;       use Test_Checks;

procedure Host_Checks is
   use type Bits;
   S     : String (Integer'Last - 2 .. Integer'Last) := "0.1";
   Short : constant String (Positive'Last - 7 .. Positive'Last) := "-1.25e-2";
   --  Exercise the numerical cell predicate on both sides of every binary
   --  exponent transition, with both signs.
   procedure Check_Cells (P : Precision) with Ghost is
      H : constant Bits := Exact.Hidden (P);
      procedure Both_Signs (Mag : Bits) is
      begin
         pragma Assert (Codec.Numerical_Recovery (P, Mag));
         pragma Assert (Codec.Numerical_Recovery (P, Sign_Bit (P) + Mag));
      end Both_Signs;
   begin
      Both_Signs (0);
      Both_Signs (1);
      for F in Bits range 1 .. Infinity (P) / H - 1 loop
         Both_Signs (F * H - 1);
         Both_Signs (F * H);
         Both_Signs (F * H + 1);
      end loop;
      Both_Signs (Infinity (P) - 1);
   end Check_Cells;
begin
   Start ("native conversions and high string bounds");
   Check (To_Bits (Float'(1.0)) = 16#3F80_0000#);
   Check (To_Bits (Long_Float'(1.0)) = 16#3FF0_0000_0000_0000#);
   for P in Precision loop
      Check_Cells (P);
      Check (Codec.Parse (P, Short) = Codec.Parse (P, "-1.25e-2"));
      declare
         Values : constant array (1 .. 3) of Bits := [0, 1, Infinity (P) - 1];
      begin
         for Mag of Values loop
            for Negative in Boolean loop
               declare
                  Raw : constant Bits :=
                    Mag + (if Negative then Sign_Bit (P) else 0);
               begin
                  if P = Binary32 then
                     declare
                        Text : constant String := Format (To_Float (Raw));
                        R    : constant Float_Result := Parse_Float (Text);
                     begin
                        Check (Text = Codec.Format (P, Raw));
                        Check (R.Status = Ok and then To_Bits (R.Value) = Raw);
                     end;
                  else
                     declare
                        Text : constant String := Format (To_Long_Float (Raw));
                        R    : constant Long_Float_Result :=
                          Parse_Long_Float (Text);
                     begin
                        Check (Text = Codec.Format (P, Raw));
                        Check (R.Status = Ok and then To_Bits (R.Value) = Raw);
                     end;
                  end if;
               end;
            end loop;
         end loop;
      end;
   end loop;
   Check (Codec.Parse (Binary32, S).Raw = To_Bits (Float'(0.1)));
   Check (Parse_Float (S) = (Ok, Float'(0.1)));
   Check (Parse_Long_Float (S) = (Ok, Long_Float'(0.1)));
   Check (Format (Float'(1.25)) = "1.25");
   Check (Format (Long_Float'(1.25)) = "1.25");
   Check (Parse_Float ("1e39").Status = Overflow);
   Check (Parse_Long_Float ("1e39") = (Ok, Long_Float'(1.0e39)));
   Check (Parse_Long_Float ("1e309").Status = Overflow);
   Check (To_Bits (Parse_Float ("-1e-999").Value) = Sign_Bit (Binary32));
   Check (To_Bits (Parse_Long_Float ("-1e-999").Value) = Sign_Bit (Binary64));
   S := "1e+";
   Check (Parse_Float (S).Status = Invalid);
   Check (Parse_Long_Float (S).Status = Invalid);
   Check (Codec.Parse (Binary64, S).Status = Invalid);
   --  Exercise the exact correction with deliberately poor predictions too.
   for P in Precision loop
      declare
         use Exact.Big;
         Tie   : constant Valid_Big_Integer := Exact.Upper (P, 2);
         Hints : constant array (1 .. 5) of Bits := [0, 1, 2, 3, Infinity (P)];
         Z     : constant String (Positive'Last - 8 .. Positive'Last) :=
           "-.000E+99";
      begin
         Check (Codec.Parse (P, Z) = (Ok, Sign_Bit (P)));
         for Hint of Hints loop
            Check (Exact.Round_Near (P, Tie, False, Hint) = 2);
            Check (Exact.Round_Near (P, Tie, True, Hint) = 3);
         end loop;
      end;
   end loop;
   Report;
end Host_Checks;
