package body BWT_Induced.Suffixes.Fast.Cursors
  with SPARK_Mode
is
   procedure Initial
     (Text : Numbers; A : S.Insertions; B : Bucket_Values; Forward : Boolean)
   is
      Time : constant Natural := (if Forward then 0 else A'Last);
   begin
      for C in B'Range loop
         for I in A'Range loop
            pragma Loop_Invariant (S.Count (A, C + 1, Forward, Time, I) = 0);
         end loop;
         pragma
           Loop_Invariant
             (for all D in 0 .. C =>
                B (D) = Value (Text, A, Forward, Time, D + 1));
      end loop;
   end Initial;

   procedure Advance
     (Text     : Numbers;
      A        : S.Insertions;
      B, After : Bucket_Values;
      Forward  : Boolean;
      Time, R  : Natural)
   is
      Next : constant Natural := S.Next_Time (Time, Forward);
   begin
      for C in B'Range loop
         S.Tick (A, Forward, Time, R, C + 1);
         pragma
           Loop_Invariant
             (for all D in 0 .. C =>
                After (D) = Value (Text, A, Forward, Next, D + 1));
      end loop;
   end Advance;

   procedure At_Row
     (Text : Numbers;
      Loc  : Slots;
      Full : Positions;
      A    : S.Insertions;
      B    : Bucket_Values;
      P    : Positive)
   is
      C : constant Positive := Text (P);
      R : constant Positive := L.Row (Text, P);
   begin
      E.Bounds (Text, Loc, Full, A, C);
      pragma
        Assert
          (Full (R) = P
             and then A (R).Letter = C
             and then A (R).Forward = F.L_Type (Text, P));
      S.Destination (A, R, F.Through (Text, 1, C - 1), F.Through (Text, 1, C));
   end At_Row;
end BWT_Induced.Suffixes.Fast.Cursors;
