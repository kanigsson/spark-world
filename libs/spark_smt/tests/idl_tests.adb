with Ada.Command_Line;
with SAT;
with SMT.IDL;     use SMT.IDL;
with SMT.IDL.Theory;
with Test_Checks; use Test_Checks;

procedure IDL_Tests is
   Small : constant Boolean := Ada.Command_Line.Argument_Count > 0;
   A     : Atom_Array (1 .. 3);
   F, M  : SAT.Assignment (A'Range);
   --  A shortest simple path has at most two edges, each of
   --  magnitude at most two. Shift the first variable to zero.
   function Oracle (Selected : SAT.Assignment) return Boolean is
   begin
      for Y in Long_Long_Integer range -4 .. 4 loop
         for Z in Long_Long_Integer range -4 .. 4 loop
            declare
               D : constant Value_Array := [0, Y, Z];
            begin
               if (for all I in A'Range =>
                     not Selected (I)
                     or else (D (A (I).X) - D (A (I).Y) <= A (I).Bound)
                             = M (I))
               then
                  return True;
               end if;
            end;
         end loop;
      end loop;
      return False;
   end Oracle;
begin
   Start ("IDL theory", Stop_On_Fail => True);
   Check (Theory.Check (0, [], [], []).Consistent);
   for Code in 0 .. (if Small then 120 else 27**3 - 1) loop
      declare
         N : Natural := (if Small then (Code * 197) mod 27**3 else Code);
      begin
         for E of A loop
            E :=
              (N mod 3 + 1,
               N / 3 mod 3 + 1,
               Long_Long_Integer (N / 9 mod 3) - 1);
            N := N / 27;
         end loop;
      end;
      for Bits in 0 .. 7 loop
         for I in M'Range loop
            M (I) := Bits / 2**(I - 1) mod 2 = 1;
            F (I) := I /= 2 or else Bits mod 3 /= 1;
         end loop;
         declare
            R : constant Theory.Result := Theory.Check (3, A, F, M);
            S : constant Theory.Result := Theory.Extend (A, F, M, [-3, 0, -2]);
         begin
            Check
              (R.Consistent = Oracle (F) and then R.Consistent = S.Consistent);
            if R.Consistent then
               Check
                 (Realizes (A, F, M, R.Values)
                  and then Realizes (A, F, M, S.Values));
            else
               Check
                 (Negative_Cycle (A, F, M, R.Edges (1 .. R.Used))
                  and then not Oracle (R.Conflict)
                  and then not Oracle (S.Conflict));
            end if;
         end;
      end loop;
   end loop;
   declare
      B : constant Atom_Array :=
        [(1, 2, Weight'First), (2, 3, Weight'First), (3, 1, Weight'Last)];
      R : constant Theory.Result :=
        Theory.Check (3, B, [True, True, True], [True, True, True]);
   begin
      Check (not R.Consistent and then R.Used = 3);
   end;
   Report;
end IDL_Tests;
