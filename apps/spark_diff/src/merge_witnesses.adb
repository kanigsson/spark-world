package body Merge_Witnesses
  with SPARK_Mode
is
   function Replay
     (Base, Left, Right : String;
      B, L, R           : Boundaries;
      LM, RM            : Matches;
      LD, RD            : Natural) return Checked is
   begin
      if not Valid (Base, Left, B, L, LM, LD)
        or else not Valid (Base, Right, B, R, RM, RD)
      then
         return (0, False, (0, False, ""));
      end if;
      declare
         P      : constant Path :=
           Join
             (B, L, R, Gaps (LM, B'Last, L'Last), Gaps (RM, B'Last, R'Last));
         Result : constant Merge_Result := Merge_Path (Base, Left, Right, P);
      begin
         return (Result.Length, True, Result);
      end;
   end Replay;
end Merge_Witnesses;
