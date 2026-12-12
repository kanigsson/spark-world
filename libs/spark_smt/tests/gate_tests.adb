with SAT;         use SAT;
with SMT.Gates;   use SMT.Gates;
with Test_Checks; use Test_Checks;

procedure Gate_Tests is
   M : Assignment (1 .. 4);
begin
   Start ("SMT gates", Stop_On_Fail => True);
   for Op in Operator loop
      for Bits in 0 .. 15 loop
         for I in M'Range loop
            M (I) := Bits / 2**(I - 1) mod 2 = 1;
         end loop;
         declare
            D : constant Definition := Encode (Op, -1, 2, -3, 4);
         begin
            Check
              (Satisfies
                 (D.Literals (1 .. D.Ends (D.Count)), D.Ends (1 .. D.Count), M)
               = (M (4) = Value (Op, not M (1), M (2), not M (3))));
         end;
      end loop;
   end loop;
   Report;
end Gate_Tests;
