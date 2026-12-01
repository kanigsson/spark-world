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
   procedure Tail_Count_At
     (Text : Symbols; Bounds, Tail, Emitted : Numbers; C : Positive)
   with
     Pre  =>
       Model.Seed_Input (Text, Emitted)
       and then Bounds'First = 1
       and then Bounds'Length >= 2
       and then Tail'First = 1
       and then Tail'Length = Bounds'Length
       and then C < Bounds'Last
       and then Tail_Counts (Text, Bounds, Tail, Emitted),
     Post =>
       Model.Count_Marked (Text, Emitted, C - 1, Text'Length)
       = Bounds (C + 1) - Tail (C + 1);

   procedure Tail_Count_At
     (Text : Symbols; Bounds, Tail, Emitted : Numbers; C : Positive)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_Counts);
   begin
      null;
   end Tail_Count_At;

   procedure Make_Tail_Counts (Text : Symbols; Bounds, Tail, Emitted : Numbers)
   with
     Pre  =>
       Model.Seed_Input (Text, Emitted)
       and then Bounds'First = 1
       and then Bounds'Length >= 2
       and then Tail'First = 1
       and then Tail'Length = Bounds'Length
       and then (for all C in 1 .. Bounds'Last - 1 =>
                   Model.Count_Marked (Text, Emitted, C - 1, Text'Length)
                   = Bounds (C + 1) - Tail (C + 1)),
     Post => Tail_Counts (Text, Bounds, Tail, Emitted);

   procedure Make_Tail_Counts (Text : Symbols; Bounds, Tail, Emitted : Numbers)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_Counts);
   begin
      null;
   end Make_Tail_Counts;

   procedure Read_Tails
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_State);
   begin
      null;
   end Read_Tails;

   procedure Start_Tails
     (Text                                       : Symbols;
      Marks, Bounds, Heads, Fixed, Loc, SA, Tail : Numbers;
      Emitted                                    : out Numbers)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_State);
   begin
      Emitted := (others => 0);
      for C in 1 .. Bounds'Last - 1 loop
         Empty_Count (Text, Emitted, C - 1, Text'Length);
         Model.Count_Successor (Text, C - 1, Text'Length);
         Disjoint_Counts (Text, Fixed, Emitted, C - 1, Text'Length);
         pragma
           Assert
             (Model.Count_Marked (Text, Emitted, C - 1, Text'Length)
                = Bounds (C + 1) - Tail (C + 1));
         pragma Assert (Tail (C + 1) in Heads (C) .. Bounds (C + 1));
         pragma
           Loop_Invariant
             (for all D in 1 .. C =>
                Model.Count_Marked (Text, Emitted, D - 1, Text'Length)
                = Bounds (D + 1) - Tail (D + 1));
         pragma
           Loop_Invariant
             (for all D in 1 .. C =>
                Tail (D + 1) in Heads (D) .. Bounds (D + 1));
      end loop;
      Make_Tail_Counts (Text, Bounds, Tail, Emitted);
   end Start_Tails;

   procedure Tail_Room
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers;
      P                                                   : Positive)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_State);
      C     : constant Natural := Symbol'Pos (Text (P));
      Added : Numbers := Emitted;
   begin
      Tail_Count_At (Text, Bounds, Tail, Emitted, C + 1);
      Added (P) := 1;
      Marked_Change (Text, Emitted, Added, P, C, Text'Length);
      Disjoint_Counts (Text, Added, Fixed, C, Text'Length);
      Model.Count_Successor (Text, C, Text'Length);
      pragma Assert (Tail (C + 2) > Heads (C + 1));
      declare
         Slot : constant Positive := Tail (C + 2) - 1;
      begin
         pragma Assert (In_Bucket (Text, Bounds, P, Slot));
         for Q in Text'Range loop
            if (Fixed (Q) > 0 or else Emitted (Q) > 0) and then Loc (Q) = Slot
            then
               Same_Bucket (Text, Bounds, P, Q, Slot);
               pragma Assert (False);
            end if;
            pragma
              Loop_Invariant
                (for all R in Text'First .. Q =>
                   (if Fixed (R) > 0 or else Emitted (R) > 0
                    then Loc (R) /= Slot));
         end loop;
      end;
   end Tail_Room;

   procedure Inserted_Tail
     (Text                                                          : Symbols;
      Marks, Bounds, Heads, Fixed, Before_SA, Before_Tail, SA, Tail : Numbers;
      Emitted, Loc                                                  :
        in out Numbers;
      P                                                             : Positive)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_State);
      Added : Numbers := Emitted;
      C     : constant Natural := Symbol'Pos (Text (P));
   begin
      Added (P) := 1;
      for B in 1 .. Bounds'Last - 1 loop
         Tail_Count_At (Text, Bounds, Before_Tail, Emitted, B);
         Marked_Change (Text, Emitted, Added, P, B - 1, Text'Length);
         pragma
           Assert
             (Tail (B + 1) = Before_Tail (B + 1) - Boolean'Pos (B = C + 1));
         pragma
           Assert
             (Model.Count_Marked (Text, Added, B - 1, Text'Length)
                = Bounds (B + 1) - Tail (B + 1));
         pragma
           Loop_Invariant
             (for all D in 1 .. B =>
                Model.Count_Marked (Text, Added, D - 1, Text'Length)
                = Bounds (D + 1) - Tail (D + 1));
      end loop;
      Make_Tail_Counts (Text, Bounds, Tail, Added);
      Emitted := Added;
      Loc (P) := Tail (C + 2);
   end Inserted_Tail;

   procedure Finish_Tails
     (Text                                                : Symbols;
      Marks, Bounds, Heads, Fixed, Emitted, Loc, SA, Tail : Numbers)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Tail_State);
   begin
      pragma Assert (Permutation (Loc));
      declare
         Inv : constant Numbers := Positions.Inverse (Loc);
      begin
         for I in SA'Range loop
            pragma Assert (Loc (Inv (I)) = I);
            pragma Assert (SA (I) = Inv (I));
            pragma Loop_Invariant (for all J in 1 .. I => SA (J) = Inv (J));
         end loop;
      end;
   end Finish_Tails;
end BWT_Induced.Placement;
