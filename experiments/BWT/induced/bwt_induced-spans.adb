package body BWT_Induced.Spans
  with SPARK_Mode
is

   procedure Empty_Factor (A : Numbers; Last : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Factor_Done);
   begin
      null;
   end Empty_Factor;

   procedure Empty_Prefix (A, Ends : Numbers; Rows : BWT.Table) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Prefix_Done);
   begin
      null;
   end Empty_Prefix;

   procedure Finish_Prefix (A, Ends : Numbers; Rows : BWT.Table) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Prefix_Done);
   begin
      null;
   end Finish_Prefix;

   procedure Append_Factor
     (Old_A, A, Ends : Numbers; Rows : BWT.Table; F, Last : Positive)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Prefix_Done);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Factor_Done);
   begin
      Preserve_Prefix (Old_A, A, Ends, Rows, F);
      for Q in 1 .. Last loop
         if A (Q) > 0 then
            if Q >= F then
               pragma Assert (Exact (A, Q, Last));
            else
               pragma Assert (Exact (A, Q, Ends (Rows (Q).First)));
            end if;
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. Q =>
                (if A (J) > 0
                 then
                   Ends (Rows (J).First) in J .. Last
                   and then Exact (A, J, Ends (Rows (J).First))));
      end loop;
   end Append_Factor;

   procedure Preserve (Old_A, A : Numbers; P, Last : Positive) is
   begin
      pragma Assert (A (P) = Old_A (P));
      pragma Assert (for all J in P + 1 .. P + A (P) - 1 => A (J) = Old_A (J));
      if P + A (P) <= Last then
         pragma Assert (A (P + A (P)) = Old_A (P + A (P)));
      end if;
   end Preserve;

   procedure Extend (Old_A, A : Numbers; P, Next, Last : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Factor_Done);
   begin
      if A (P) > 0 then
         pragma Assert (P + A (P) = Next);
         pragma Assert (Exact (A, P, Last));
      end if;
      for Q in P + 1 .. Last loop
         if A (Q) > 0 then
            pragma Assert (Old_A (Q) = A (Q));
            Preserve (Old_A, A, Q, Last);
         end if;
         pragma
           Loop_Invariant
             (for all J in P .. Q => (if A (J) > 0 then Exact (A, J, Last)));
      end loop;
   end Extend;

   procedure Preserve_Prefix
     (Old_A, A, Ends : Numbers; Rows : BWT.Table; Cut : Positive) is
   begin
      for Q in 1 .. Cut - 1 loop
         if A (Q) > 0 then
            pragma Assert (Old_A (Q) > 0);
            Preserve (Old_A, A, Q, Ends (Rows (Q).First));
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. Q =>
                (if A (J) > 0
                 then
                   Ends (Rows (J).First) in J .. Cut - 1
                   and then Exact (A, J, Ends (Rows (J).First))));
      end loop;
   end Preserve_Prefix;

end BWT_Induced.Spans;
