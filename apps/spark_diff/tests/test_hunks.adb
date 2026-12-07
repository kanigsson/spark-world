with Diff_Hunks;  use Diff_Hunks;
with Spark_Diffs; use Spark_Diffs;
with Test_Checks; use Test_Checks;

procedure Test_Hunks is
begin
   Start ("test_hunks");
   for N in 0 .. 9 loop
      for Code in 0 .. 2**N - 1 loop
         for Context in 0 .. 4 loop
            declare
               S     : Script (1 .. N);
               V     : Mask (1 .. N);
               H     : Hunks (1 .. N);
               Count : Natural;
               Seen  : array (1 .. N) of Natural := (others => 0);
            begin
               for I in S'Range loop
                  S (I).Kind :=
                    (if (Code / 2**(I - 1)) mod 2 = 1 then Delete else Keep);
               end loop;
               Mark (S, Context, V);
               Group (V, H, Count);
               for I in S'Range loop
                  declare
                     Expected : Boolean := False;
                  begin
                     for J in S'Range loop
                        if S (J).Kind /= Keep and then abs (I - J) <= Context
                        then
                           Expected := True;
                        end if;
                     end loop;
                     Check
                       (V (I) = Expected,
                        "context matches independent quadratic oracle");
                  end;
               end loop;
               for G of H (1 .. Count) loop
                  Check (G.First <= G.Last, "nonempty hunk");
                  Check
                    (G.First = 1 or else not V (G.First - 1), "left maximal");
                  Check
                    (G.Last = N or else not V (G.Last + 1), "right maximal");
                  for I in G.First .. G.Last loop
                     Seen (I) := Seen (I) + 1;
                  end loop;
               end loop;
               for I in V'Range loop
                  Check
                    (Seen (I) = Boolean'Pos (V (I)),
                     "exact coverage without duplicates");
               end loop;
            end;
         end loop;
      end loop;
   end loop;
   Report;
end Test_Hunks;
