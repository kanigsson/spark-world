package body Merge_Paths
  with SPARK_Mode
is
   procedure Prove_Index (Text : String; E : Boundaries)
   with
     Ghost,
     Pre  =>
       Supported (Text)
       and then E'Last <= Text'Length
       and then Frames (Text, E),
     Post => Indexed (Text, E)
   is
   begin
      null;
   end Prove_Index;

   function Lines (Text : String) return Boundaries is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Frames);
      E : Boundaries (0 .. Line_Count (Text));
   begin
      Split (Text, E);
      Prove_Index (Text, E);
      return E;
   end Lines;

   function Alignment (Base, Side : String; B, S : Boundaries) return Matches
   is
      P    : Matches (1 .. Natural'Min (B'Last, S'Last));
      Last : Natural;
   begin
      Match_Lines (Base, Side, B, S, P, Last);
      return P (1 .. Last);
   end Alignment;

   function Gaps (P : Matches; N, M : Size) return Cut_Map is
   begin
      return Map : Cut_Map (0 .. 2 * N + 1) do
         Build (P, N, M, Map);
      end return;
   end Gaps;

   procedure Order (E : Boundaries; A, B : Natural)
   with
     Ghost,
     Pre  => Sorted (E) and then A <= B and then B <= E'Last,
     Post => E (A) <= E (B)
   is
   begin
      for I in A + 1 .. B loop
         pragma Loop_Invariant (E (A) <= E (I));
      end loop;
   end Order;

   function Join (B, L, R : Boundaries; LC, RC : Cut_Map) return Path is
      P : Path (LC'Range) := [others => Origin];
   begin
      for I in 1 .. LC'Last loop
         Order (B, (I - 1) / 2, I / 2);
         Order (L, LC (I - 1).Position, LC (I).Position);
         Order (R, RC (I - 1).Position, RC (I).Position);
         Order (B, I / 2, B'Last);
         Order (L, LC (I).Position, L'Last);
         Order (R, RC (I).Position, R'Last);
         if LC (I).Enabled and RC (I).Enabled then
            P (I) := (B (I / 2), L (LC (I).Position), R (RC (I).Position));
         else
            P (I) := P (I - 1);
         end if;
         pragma Loop_Invariant (P (0) = Origin);
         pragma
           Loop_Invariant
             (Precedes
                (P (I),
                 (B (I / 2), L (LC (I).Position), R (RC (I).Position))));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Precedes (P (J - 1), P (J))
                and then Precedes (P (J), (B (B'Last), L (L'Last), R (R'Last)))
                and then P (J)
                         = (if LC (J).Enabled and RC (J).Enabled
                            then
                              (B (J / 2),
                               L (LC (J).Position),
                               R (RC (J).Position))
                            else P (J - 1)));
      end loop;
      return P;
   end Join;
end Merge_Paths;
