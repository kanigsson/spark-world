with Float_Text;        use Float_Text;
with Float_Text.Codec;
with Float_Text.Exact;
with Float_Text.Native; use Float_Text.Native;
with Test_Checks;       use Test_Checks;

procedure Host_Checks is
   use type Bits;
   S     : String (Integer'Last - 2 .. Integer'Last) := "0.1";
   Short : constant String (Positive'Last - 7 .. Positive'Last) := "-1.25e-2";
   --  Exercise the hypothesis independently of the conditional postcondition.
   --  A broken selector which always chose the exact fallback would fail here.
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
   Start ("native bits and high string bounds");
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
                  Check
                    ((if P = Binary32
                      then To_Bits (To_Float (Raw))
                      else To_Bits (To_Long_Float (Raw)))
                     = Raw);
               end;
            end loop;
         end loop;
      end;
   end loop;
   Check (Codec.Parse (Binary32, S).Raw = To_Bits (Float'(0.1)));
   S := "1e+";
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
