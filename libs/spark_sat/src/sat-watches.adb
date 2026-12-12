package body SAT.Watches
  with SPARK_Mode
is
   --  Bound storage by the clause count even with sparse variable IDs.
   --  A chain can contain other literals, checked on lookup.
   function Bucket (L : Literal; Count : Positive) return Positive
   is (1 + (abs L - 1) mod Count)
   with Post => Bucket'Result <= Count;

   procedure Build (T : out Table; Literals : Literal_Array; Ends : End_Array)
   is
   begin
      T.Nodes := [others => [others => (0, 0)]];
      T.Heads := [others => [others => 0]];
      for C in Ends'Range loop
         declare
            First : constant Positive := Start (Ends, C);
         begin
            if First < Ends (C) then
               for Side in Boolean loop
                  declare
                     I : constant Positive := First + Boolean'Pos (Side);
                     L : constant Literal := Literals (I);
                     B : constant Positive := Bucket (L, T.Clauses);
                  begin
                     T.Nodes (C) (Side) := (I, T.Heads (B) (L > 0));
                     T.Heads (B) (L > 0) := (if Side then C else -C);
                  end;
               end loop;
            end if;
         end;
      end loop;
   end Build;

   procedure Probe
     (T            : in out Table;
      Literals     : Literal_Array;
      Ends         : End_Array;
      Fixed, Model : Assignment;
      Trigger      : Literal;
      C            : out Natural)
   is
      Chain   : Positive;
      Current : Link;
      Prev    : Link := 0;
   begin
      C := 0;
      if T.Clauses = 0
        or else not Fixed (abs Trigger)
        or else Holds (Trigger, Model)
      then
         return;
      end if;
      Chain := Bucket (Trigger, T.Clauses);
      Current := T.Heads (Chain) (Trigger > 0);
      --  Bound traversal by the total number of nodes. Correctness and
      --  termination of the solver never rely on completeness of this index.
      for Step in 1 .. 2 * T.Clauses loop
         pragma Loop_Invariant (abs Prev <= T.Clauses);
         exit when Current = 0 or else abs Current > T.Clauses;
         declare
            Id    : constant Positive := abs Current;
            Side  : constant Boolean := Current > 0;
            W     : constant Watch := T.Nodes (Id) (Side);
            Other : constant Natural := T.Nodes (Id) (not Side).Index;
            First : constant Positive := Start (Ends, Id);
            Last  : constant Natural := Ends (Id);
            Moved : Boolean := False;
         begin
            if W.Index in First .. Last
              and then Literals (W.Index) = Trigger
              and then Other in First .. Last
              and then Other /= W.Index
              and then (not Fixed (abs Literals (Other))
                        or else not Holds (Literals (Other), Model))
            then
               declare
                  Replacement : Natural := 0;
               begin
                  for I in First .. Last loop
                     if I /= Other
                       and then (not Fixed (abs Literals (I))
                                 or else Holds (Literals (I), Model))
                     then
                        Replacement := I;
                        exit;
                     end if;
                     pragma Loop_Invariant (Replacement = 0);
                     pragma
                       Loop_Invariant
                         (for all J in First .. I =>
                            (if J /= Other
                             then
                               Fixed (abs Literals (J))
                               and not Holds (Literals (J), Model)));
                  end loop;
                  if Replacement = 0 then
                     C := Id;
                     return;
                  end if;
                  declare
                     L : constant Literal := Literals (Replacement);
                     B : constant Positive := Bucket (L, T.Clauses);
                  begin
                     T.Nodes (Id) (Side).Index := Replacement;
                     if B /= Chain or else (L > 0) /= (Trigger > 0) then
                        --  Detach the current node before prepending it to
                        --  the new chain. Collisions need no relinking.
                        if Prev = 0 then
                           T.Heads (Chain) (Trigger > 0) := W.Next;
                        else
                           T.Nodes (abs Prev) (Prev > 0).Next := W.Next;
                        end if;
                        T.Nodes (Id) (Side).Next := T.Heads (B) (L > 0);
                        T.Heads (B) (L > 0) := Current;
                        Moved := True;
                     end if;
                  end;
               end;
            end if;
            if not Moved then
               Prev := Current;
            end if;
            Current := W.Next;
         end;
      end loop;
   end Probe;
end SAT.Watches;
