with BWT_Induced.Positions;

package body BWT_Induced.Placement
  with SPARK_Mode
is
   procedure Marked_Change
     (Text          : Symbols;
      Before, After : Numbers;
      P             : Positive;
      Value, Size   : Natural) is
   begin
      if Size > 0 then
         Marked_Change (Text, Before, After, P, Value, Size - 1);
      end if;
   end Marked_Change;

   procedure Disjoint_Counts
     (Text : Symbols; A, B : Numbers; Value, Size : Natural) is
   begin
      if Size > 0 then
         Disjoint_Counts (Text, A, B, Value, Size - 1);
      end if;
   end Disjoint_Counts;

   procedure Same_Bucket (Text : Symbols; Bounds : Numbers; P, Q, I : Positive)
   is
      CP : constant Natural := Symbol'Pos (Text (P));
      CQ : constant Natural := Symbol'Pos (Text (Q));
   begin
      if CP < CQ then
         Model.Count_Bounds (Text, CP + 1, CQ, Text'Length);
         pragma Assert (False);
      elsif CQ < CP then
         Model.Count_Bounds (Text, CQ + 1, CP, Text'Length);
         pragma Assert (False);
      end if;
   end Same_Bucket;

   procedure Empty_Count
     (Text : Symbols; Marks : Numbers; Value, Size : Natural)
   with
     Pre                =>
       Model.Seed_Input (Text, Marks)
       and then Size <= Text'Length
       and then (for all P in Marks'Range => Marks (P) = 0),
     Post               => Model.Count_Marked (Text, Marks, Value, Size) = 0,
     Subprogram_Variant => (Decreases => Size);

   procedure Empty_Count
     (Text : Symbols; Marks : Numbers; Value, Size : Natural) is
   begin
      if Size > 0 then
         Empty_Count (Text, Marks, Value, Size - 1);
      end if;
   end Empty_Count;

   procedure Later_Bucket
     (Text : Symbols; Bounds : Numbers; P, Q, I : Positive) is
   begin
      Model.Count_Bounds
        (Text, Symbol'Pos (Text (Q)) + 1, Symbol'Pos (Text (P)), Text'Length);
   end Later_Bucket;

   procedure Original_Seeds (Text : Symbols; Marks, Bounds, SA : Numbers) is
   begin
      for I in SA'Range loop
         if SA (I) > 0 then
            Model.Marked_Prefix
              (Text, Marks, Symbol'Pos (Text (SA (I))), SA (I), Text'Length);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if SA (J) > 0
                 then
                   In_Bucket (Text, Bounds, SA (J), J)
                   and then J
                            + Model.Count_Marked
                                (Text,
                                 Marks,
                                 Symbol'Pos (Text (SA (J))),
                                 Text'Length)
                            >= Bounds (Symbol'Pos (Text (SA (J))) + 2)));
      end loop;
   end Original_Seeds;

   procedure Start
     (Text                      : Symbols;
      Marks, Bounds, SA, Cursor : Numbers;
      Seen, Loc                 : out Numbers) is
   begin
      Seen := (others => 0);
      Loc := Positions.Locations (SA);
      for C in 1 .. Bounds'Last - 1 loop
         Empty_Count (Text, Seen, C - 1, Text'Length);
         pragma
           Loop_Invariant
             (for all D in 1 .. C =>
                Model.Count_Marked (Text, Seen, D - 1, Text'Length) = 0);
      end loop;
   end Start;

   procedure Coverage
     (Text : Symbols; Marks, Bounds, SA, Cursor, Seen, Loc : Numbers) is
   begin
      for P in Text'Range loop
         if Marks (P) > 0 or else Seen (P) > 0 then
            pragma Assert (SA (Loc (P)) = P);
            pragma Assert (for some I in SA'Range => SA (I) = P);
         end if;
         pragma
           Loop_Invariant
             (for all Q in 1 .. P =>
                (if Marks (Q) > 0 or else Seen (Q) > 0
                 then (for some I in SA'Range => SA (I) = Q)));
      end loop;
   end Coverage;

   procedure Free_Head
     (Text                                 : Symbols;
      Marks, Bounds, SA, Cursor, Seen, Loc : Numbers;
      P                                    : Positive)
   is
      After : Numbers := Seen;
      C     : constant Natural := Symbol'Pos (Text (P));
      Head  : constant Positive := Cursor (C + 1);
   begin
      After (P) := 1;
      Marked_Change (Text, Seen, After, P, C, Text'Length);
      Disjoint_Counts (Text, After, Marks, C, Text'Length);
      Model.Count_Successor (Text, C, Text'Length);
      pragma
        Assert
          (Head + Model.Count_Marked (Text, Marks, C, Text'Length)
             < Bounds (C + 2));
      pragma Assert (In_Bucket (Text, Bounds, P, Head));
      pragma Assert (Head in SA'Range);
      if SA (Head) > 0 then
         Same_Bucket (Text, Bounds, P, SA (Head), Head);
         pragma Assert (False);
      end if;
   end Free_Head;
   procedure Inserted
     (Text                                                : Symbols;
      Marks, Bounds, Before_SA, Before_Cursor, SA, Cursor : Numbers;
      Seen, Loc                                           : in out Numbers;
      P                                                   : Positive)
   is
      Before_Seen : constant Numbers := Seen;
      C           : constant Natural := Symbol'Pos (Text (P));
   begin
      Free_Head (Text, Marks, Bounds, Before_SA, Before_Cursor, Seen, Loc, P);
      Seen (P) := 1;
      Loc (P) := Before_Cursor (C + 1);
      for D in 1 .. Bounds'Last - 1 loop
         Marked_Change (Text, Before_Seen, Seen, P, D - 1, Text'Length);
         pragma
           Loop_Invariant
             (for all E in 1 .. D =>
                Cursor (E)
                = Bounds (E)
                  + Model.Count_Marked (Text, Seen, E - 1, Text'Length));
      end loop;
   end Inserted;
   procedure Start_Tail
     (Text                                   : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor : Numbers;
      Loc                                    : in out Numbers;
      Fresh                                  : out Numbers)
   is
      Original : constant Numbers := Loc;
   begin
      for P in Loc'Range loop
         if Marks (P) > 0 then
            Loc (P) := 0;
         end if;
         pragma
           Loop_Invariant
             (for all Q in 1 .. P =>
                Loc (Q) = (if Marks (Q) > 0 then 0 else Original (Q)));
         pragma
           Loop_Invariant
             (for all Q in P + 1 .. Loc'Last => Loc (Q) = Original (Q));
      end loop;
      Fresh := (others => 0);
      for I in SA'Range loop
         if SA (I) > 0 and then Base (SA (I)) > 0 then
            Fresh (I) := 1;
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Fresh (J)
                = Boolean'Pos (SA (J) > 0 and then Base (SA (J)) > 0));
      end loop;
   end Start_Tail;

   procedure Free_Tail
     (Text                                                     : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh : Numbers;
      P                                                        : Positive)
   is
      After : Numbers := Seen;
      C     : constant Natural := Symbol'Pos (Text (P));
      Tail  : constant Positive := Cursor (C + 2);
   begin
      After (P) := 1;
      Marked_Change (Text, Seen, After, P, C, Text'Length);
      Model.Count_Successor (Text, C, Text'Length);
      pragma Assert (Tail > Split (C + 1));
      pragma Assert (Tail >= 2);
      pragma Assert (Tail - 1 in SA'Range);
      pragma Assert (In_Bucket (Text, Bounds, P, Tail - 1));
      if Fresh (Tail - 1) > 0 then
         Same_Bucket (Text, Bounds, P, SA (Tail - 1), Tail - 1);
         pragma Assert (False);
      end if;
   end Free_Tail;

   procedure Inserted_Tail
     (Text                                                             :
        Symbols;
      Marks, Bounds, Split, Base, Before_SA, Before_Cursor, SA, Cursor :
        Numbers;
      Seen, Loc, Fresh                                                 :
        in out Numbers;
      P                                                                :
        Positive)
   is
      Original_Seen : constant Numbers := Seen;
      C             : constant Natural := Symbol'Pos (Text (P));
   begin
      Free_Tail
        (Text,
         Marks,
         Bounds,
         Split,
         Base,
         Before_SA,
         Before_Cursor,
         Seen,
         Loc,
         Fresh,
         P);
      Seen (P) := 1;
      Loc (P) := Before_Cursor (C + 2) - 1;
      Fresh (Loc (P)) := 1;
      for D in 2 .. Bounds'Last loop
         Marked_Change (Text, Original_Seen, Seen, P, D - 2, Text'Length);
         pragma
           Loop_Invariant
             (for all E in 2 .. D =>
                Cursor (E)
                + Model.Count_Marked (Text, Seen, E - 2, Text'Length)
                = Bounds (E)
                  + Model.Count_Marked (Text, Base, E - 2, Text'Length));
      end loop;
   end Inserted_Tail;
   procedure Finish_Tail
     (Text                                                     : Symbols;
      Marks, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh : Numbers) is
   begin
      Positions.Total_Coverage (SA, Loc);
   end Finish_Tail;
end BWT_Induced.Placement;
