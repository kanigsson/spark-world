package body BWT_Induced.Suffixes.Fast.Names.Indexing
  with SPARK_Mode
is
   procedure Tagged_Halves (Pos, List : Slots; Capacity : Natural) is
      procedure Distinct (J, K : Positive)
      with
        Pre  =>
          Tagged_Seeds (Pos, List, Capacity)
          and then J in List'Range
          and then K in J + 1 .. List'Last,
        Post => Distinct_Indices (List (J), List (K));
      procedure Distinct (J, K : Positive) is
         P : constant Positive := Signed_Row (Pos, abs List (J));
         Q : constant Positive := Signed_Row (Pos, abs List (K));
      begin
         pragma
           Assert
             (Pos (P) = abs List (J)
                and then Pos (Q) = abs List (K)
                and then P /= Q);
         if P < Q then
            pragma Assert (Pos (P) / 2 < Pos (Q) / 2);
         else
            pragma Assert (Pos (Q) / 2 < Pos (P) / 2);
         end if;
      end Distinct;
      procedure Row (J : Positive)
      with
        Pre  => Tagged_Seeds (Pos, List, Capacity) and then J in List'Range,
        Post =>
          (for all H in J + 1 .. List'Last =>
             Distinct_Indices (List (J), List (H)));
      procedure Row (J : Positive) is
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Distinct_Indices);
      begin
         for K in J + 1 .. List'Last loop
            Distinct (J, K);
            pragma
              Loop_Invariant
                (for all H in J + 1 .. K =>
                   Distinct_Indices (List (J), List (H)));
         end loop;
      end Row;
   begin
      for J in List'Range loop
         Row (J);
         pragma
           Loop_Invariant
             (for all X in 1 .. J =>
                (for all H in X + 1 .. List'Last =>
                   Distinct_Indices (List (X), List (H))));
      end loop;
   end Tagged_Halves;

   procedure Index_Classes
     (List : Slots; Index : out Slots; Classes : out Natural) is
   begin
      Classes := 0;
      for R in List'Range loop
         Index (abs List (R) / 2) := Classes;
         Classes := Classes + Boolean'Pos (List (R) < 0);
         pragma Loop_Invariant (Classes = Marks (List, R));
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                Index (abs List (J) / 2)'Initialized
                and then Index (abs List (J) / 2) = Marks (List, J - 1));
      end loop;
   end Index_Classes;

   procedure Gather (Pos, A : Slots; Rows : out Slots) is
   begin
      --  Write directly to the destination. An iterated array aggregate
      --  materializes a temporary proportional to the number of landmarks.
      for R in Rows'Range loop
         Rows (R) := Pos (A (R));
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                Rows (J)'Initialized and then Rows (J) = Pos (A (J)));
      end loop;
   end Gather;
   procedure Flip_Ends (List : in out Slots) is
      Last : Boolean := True;
   begin
      for R in reverse List'Range loop
         declare
            V : constant Integer := List (R);
         begin
            List (R) := (if Last then -abs V else abs V);
            Last := V < 0;
         end;
         pragma Loop_Invariant (Last = (List'Loop_Entry (R) < 0));
         pragma
           Loop_Invariant
             (for all J in R .. List'Last =>
                abs List (J) = abs List'Loop_Entry (J)
                and then (List (J) < 0)
                         = (J = List'Last
                            or else List'Loop_Entry (J + 1) < 0));
      end loop;
   end Flip_Ends;

   procedure Take_Absolute (List : in out Slots) is
   begin
      for R in List'Range loop
         List (R) := abs List (R);
         pragma
           Loop_Invariant
             (for all J in List'First .. R =>
                List (J) = abs List'Loop_Entry (J));
      end loop;
   end Take_Absolute;

end BWT_Induced.Suffixes.Fast.Names.Indexing;
