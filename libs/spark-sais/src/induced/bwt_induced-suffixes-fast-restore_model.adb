package body BWT_Induced.Suffixes.Fast.Restore_Model
  with SPARK_Mode
is
   function Model (Text : Numbers; Seeds : Slots) return Witness is
      Loc  : constant Slots := L.Locations (Text, Seeds);
      Full : constant Positions := L.All_Rows (Text);
      A    : constant S.Insertions := E.Build (Text, Seeds, Loc, Full);
      W    : State.Images (Text'Range) := [others => (0, 0, 0, 1)];
   begin
      for I in Text'Range loop
         declare
            P : constant Positive := Full (I);
         begin
            L.Direction (Text, Seeds, Loc, P);
            W (I) :=
              (Seeds (I),
               L.Forward_Value (Text, Seeds (I), P),
               L.Backward_Value (Text, P),
               P);
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                W (J).Position = Full (J)
                and then W (J).Initial = Seeds (J)
                and then W (J).Forward
                         = L.Forward_Value (Text, Seeds (J), Full (J))
                and then W (J).Backward = L.Backward_Value (Text, Full (J)));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if A (J).Forward
                 then
                   A (J).Source < J
                   and then W (J).Backward = State.Flip (W (J).Forward)
                 else
                   A (J).Source in J + 1 .. A'Last
                   and then W (J).Initial = W (J).Forward));
      end loop;
      pragma Assert (State.Valid (A, W));
      return (Text'Last, Seeds, Loc, Full, A, W);
   end Model;

   procedure Start
     (Text : Numbers; M : Witness; SA : Slots; Head : Bucket_Values) is
   begin
      C.Initial (Text, M.A, Head, True);
   end Start;

   procedure Turn
     (Text : Numbers; M : Witness; SA : Slots; Head, Tail : Bucket_Values) is
   begin
      State.Reverse_Scan (M.A, M.W, SA);
      C.Initial (Text, M.A, Tail, False);
   end Turn;

   procedure Finish
     (Text : Numbers; M : Witness; SA : Slots; Tail : Bucket_Values) is
   begin
      pragma Assert (for all I in SA'Range => SA (I) = M.Full (I));
   end Finish;

   procedure Prepare
     (Text    : Numbers;
      M       : Witness;
      SA      : Slots;
      B       : Bucket_Values;
      Forward : Boolean;
      Time    : Natural)
   is
      P : constant Natural := Emit (Text, M, Forward, Time);
      R : constant Natural := Target (Text, M, Forward, Time);
   begin
      E.Unique_Write (Text, M.Seeds, M.Loc, M.Full, M.A, Forward, Time);
      pragma Assert (State.Single_Write (M.A, Forward, Time, R));
      if Time > 0 then
         if Forward then
            State.Read_Forward (M.A, M.W, SA, Time);
         else
            State.Read_Backward (M.A, M.W, SA, Time);
            pragma Assert (SA (Time) = L.Backward_Value (Text, M.Full (Time)));
         end if;
      end if;
      if P > 0 then
         pragma Assert (R in M.Full'Range and then M.Full (R) = P);
         pragma
           Assert (M.A (R).Forward = Forward and then M.A (R).Source = Time);
         L.Direction (Text, M.Seeds, M.Loc, P);
         C.At_Row (Text, M.Loc, M.Full, M.A, B, P);
         if Forward then
            pragma
              Assert
                (M.W (R).Forward = L.Forward_Value (Text, M.Seeds (R), P));
         else
            pragma Assert (M.W (R).Backward = L.Backward_Value (Text, P));
         end if;
      end if;
   end Prepare;
   procedure Advance
     (Text          : Numbers;
      M             : Witness;
      Before, After : Slots;
      B, Next       : Bucket_Values;
      Forward       : Boolean;
      Time          : Natural)
   is
      R : constant Natural := Target (Text, M, Forward, Time);
   begin
      C.Advance (Text, M.A, B, Next, Forward, Time, R);
      if Forward then
         State.Advance_Forward (M.A, M.W, Before, After, Time, R);
      else
         State.Advance_Backward (M.A, M.W, Before, After, Time, R);
      end if;
   end Advance;
end BWT_Induced.Suffixes.Fast.Restore_Model;
