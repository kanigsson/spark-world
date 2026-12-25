package body Spark_Re_Trees.Matching.Testing is
   procedure Check_Stale_Indices is
      P     : Program (4, 0);
      Work  : Matcher (4);
      Found : Boolean;
   begin
      --  An epsilon cycle at the entry forces the general simulator.
      --  Its exit forks twice to the same byte test.
      P.Count := 4;
      P.Start := 4;
      P.Restart.Id := P.Start;
      P.Valid := True;
      P.Code (1) := Encode (Accept_State, 0, 0);
      P.Code (2) := Encode (Consume, 1, 0, Character'Pos ('x'));
      P.Code (3) := Encode (Split, 2, 2);
      P.Code (4) := Encode (Split, 4, 3);
      pragma Assert (Well_Formed (P));

      Initialize (Work);
      --  This empty set is valid. As soon as the first state is
      --  inserted, the other indices also point into the active prefix.
      Work.Current.Index := [others => (Id => 1)];
      for Pass in 1 .. 2 loop
         Search_With (P, "yx", Work, Found);
         if not Found then
            raise Program_Error with "stale index hid a reachable state";
         end if;
         Search_With (P, "y", Work, Found);
         if Found then
            raise Program_Error with "stale accepting state";
         end if;
         Full_Match_With (P, "x", Work, Found);
         if not Found then
            raise Program_Error with "duplicate successors";
         end if;
      end loop;
   end Check_Stale_Indices;
end Spark_Re_Trees.Matching.Testing;
