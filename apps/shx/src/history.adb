package body History
  with SPARK_Mode
is
   procedure Ordered (H : Stack; Serial : Revision_Id; From : Depth)
   with
     Ghost => Static,
     Pre   => Valid (H, Serial) and From <= H.Size,
     Post  =>
       (for all I in From .. H.Size => H.Marks (I).Stop >= H.Marks (From).Stop)
   is
   begin
      for I in From .. H.Size loop
         pragma
           Loop_Invariant
             (for all J in From .. I =>
                H.Marks (J).Stop >= H.Marks (From).Stop);
      end loop;
   end Ordered;

   procedure Push (H : in out Stack; D : Document; Serial : Revision_Id) is
      Old  : constant Index := H.Marks;
      Used : constant Offset := Old (H.Size).Stop;
      Drop : Depth := 0;
   begin
      while Drop < H.Size
        and then (H.Size - Drop = Depth'Last
                  or else Used - Old (Drop).Stop + D.N > Capacity)
      loop
         Drop := Drop + 1;
         pragma Loop_Invariant (Drop in 1 .. H.Size);
         pragma
           Loop_Invariant
             (H.Size - Drop + 1 = Depth'Last
                or else Used - Old (Drop - 1).Stop + D.N > Capacity);
         pragma Loop_Variant (Increases => Drop);
      end loop;
      Ordered (H, Serial, Drop);
      declare
         Cut  : constant Offset := Old (Drop).Stop;
         Keep : constant Depth := H.Size - Drop;
         Rest : constant Offset := Used - Cut;
      begin
         if Drop > 0 then
            H.Data (1 .. Rest) := H.Data (Cut + 1 .. Used);
         end if;
         for I in 1 .. Keep loop
            H.Marks (I) :=
              (Old (I + Drop).Stop - Cut, Old (I + Drop).S, Old (I + Drop).Id);
            pragma Loop_Invariant (H.Marks (0).Stop = 0);
            pragma
              Loop_Invariant
                (Static => Valid ((H with delta Size => I), Serial));
            pragma
              Loop_Invariant
                (for all J in 1 .. I =>
                   H.Marks (J).Stop = Old (J + Drop).Stop - Cut
                   and H.Marks (J).S = Old (J + Drop).S
                   and H.Marks (J).Id = Old (J + Drop).Id);
         end loop;
         pragma Assert (H.Marks (Keep).Stop = Rest);
         H.Data (Rest + 1 .. Rest + D.N) := Slice (D.B, 1, D.N + 1);
         H.Size := Keep + 1;
         H.Marks (H.Size) := (Rest + D.N, D.S, D.Id);
      end;
   end Push;

   procedure Travel
     (Src, Dst : in out Stack; D : in out Document; Serial : Revision_Id)
   is
      M : constant Marker := Src.Marks (Src.Size);
      A : constant Offset := Src.Marks (Src.Size - 1).Stop;
   begin
      Push (Dst, D, Serial);
      D.N := M.Stop - A;
      Load (D.B, Src.Data (A + 1 .. M.Stop));
      D.Id := M.Id;
      D.S := M.S;
      Src.Size := Src.Size - 1;
   end Travel;
end History;
