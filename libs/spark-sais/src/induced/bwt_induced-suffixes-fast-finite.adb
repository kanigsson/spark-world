package body BWT_Induced.Suffixes.Fast.Finite
  with SPARK_Mode
is
   procedure Count_Suffix
     (Text : Numbers; A, B : Positive; Letter : Natural; L, Prev : Boolean) is
   begin
      if A < B then
         Count_Suffix (Text, A + 1, B, Letter, L, Prev);
      end if;
   end Count_Suffix;

   procedure Next_Bucket (Text : Numbers; P, Letter : Positive) is
   begin
      if P <= Text'Last then
         Next_Bucket (Text, P + 1, Letter);
      end if;
   end Next_Bucket;

   procedure Next_Queue_Bucket (Text : Numbers; P, Letter : Positive) is
   begin
      if P <= Text'Last then
         Next_Queue_Bucket (Text, P + 1, Letter);
      end if;
   end Next_Queue_Bucket;

   procedure Queue_Totals (Text : Numbers; P, Limit : Positive) is
   begin
      if P <= Text'Last then
         Queue_Totals (Text, P + 1, Limit);
      end if;
   end Queue_Totals;

   procedure Seed_Interval (Text : Numbers; A, B : Positive; Letter : Natural)
   is
   begin
      if A < B then
         Seed_Interval (Text, A + 1, B, Letter);
      end if;
   end Seed_Interval;

   procedure Population_Order
     (Text : Numbers; P : Positive; Low, High : Natural; Kind : Queue_Kind) is
   begin
      if P <= Text'Last then
         Population_Order (Text, P + 1, Low, High, Kind);
      end if;
   end Population_Order;

   procedure Seed_Row (Text : Numbers; First, P : Positive) is
   begin
      Next_Queue_Bucket (Text, First + 1, Text (P));
      Count_Suffix (Text, First + 1, P, Text (P), False, True);
   end Seed_Row;

   procedure Separate_Seeds (Text : Numbers; First, P, Q : Positive) is
   begin
      if Text (P) = Text (Q) then
         Count_Suffix (Text, P + 1, Q, Text (Q), False, True);
      else
         Seed_Row (Text, First, P);
         Seed_Row (Text, First, Q);
         if Text (P) < Text (Q) then
            Population_Order (Text, First + 1, Text (P), Text (Q) - 1, Left);
         else
            Population_Order (Text, First + 1, Text (Q), Text (P) - 1, Left);
         end if;
      end if;
   end Separate_Seeds;

   procedure Count_Order (Stops : Boundaries; A, B : Natural) is
   begin
      if A < B then
         Count_Order (Stops, A, B - 1);
      end if;
   end Count_Order;

   procedure Decode
     (S      : String;
      Stops  : Boundaries;
      Docs   : Natural;
      Text   : Numbers;
      SA     : Slots;
      Result : Positions)
   is
      procedure Translate_Keys (A, B : Positive)
      with
        Pre  =>
          Supported (S, Stops)
          and then Docs = Ends_Through (Stops, Stops'Length)
          and then Compact (S, Stops, Docs, A) <= Compact (S, Stops, Docs, B),
        Post => Key (S, Stops, A) <= Key (S, Stops, B)
      is
      begin
         if Is_Stop (Stops, A) then
            Count_Order (Stops, A, Stops'Length);
         end if;
         if Is_Stop (Stops, B) then
            Count_Order (Stops, B, Stops'Length);
            Count_Order (Stops, 0, B);
            if Is_Stop (Stops, A) and then B < A then
               Count_Order (Stops, B, A);
            end if;
         end if;
         if Is_Stop (Stops, A) then
            Count_Order (Stops, 0, A);
         end if;
      end Translate_Keys;
      procedure Decode_Pair (A, B : Positive)
      with
        Pre  =>
          Supported (S, Stops)
          and then Text'First = 1
          and then Text'Length = S'Length
          and then Docs = Ends_Through (Stops, Stops'Length)
          and then (for all I in S'Range =>
                      Text (I) = Compact (S, Stops, Docs, I))
          and then A in S'Range
          and then B in S'Range
          and then Finite_LE (Text, A, B),
        Post => Before (S, Stops, A, B)
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Finite_LE);
         procedure Convert_Prefix (K : Natural)
         with
           Pre                =>
             Supported (S, Stops)
             and then Text'First = 1
             and then Text'Length = S'Length
             and then Docs = Ends_Through (Stops, Stops'Length)
             and then (for all I in S'Range =>
                         Text (I) = Compact (S, Stops, Docs, I))
             and then A in S'Range
             and then B in S'Range
             and then Common (S, Stops, A, B, K),
           Post               => Finite_Common (Text, A, B, K),
           Subprogram_Variant => (Decreases => K)
         is
         begin
            if K > 0 then
               Convert_Prefix (K - 1);
               pragma Assert (Text (A + (K - 1)) = Text (B + (K - 1)));
            end if;
         end Convert_Prefix;
      begin
         for H in 0 .. S'Last - Positive'Max (A, B) + 1 loop
            if Common (S, Stops, A, B, H) then
               Convert_Prefix (H);
               pragma Assert (End_Key (Text, A + H) <= End_Key (Text, B + H));
               Translate_Keys (A + H, B + H);
            end if;
            pragma
              Loop_Invariant
                (for all K in 0 .. H =>
                   (if Common (S, Stops, A, B, K)
                    then Key (S, Stops, A + K) <= Key (S, Stops, B + K)));
         end loop;
      end Decode_Pair;
   begin
      pragma Assert (BWT.Ranks.Permutation (Result));
      for I in Result'Range loop
         for J in I + 1 .. Result'Last loop
            Decode_Pair (Result (I), Result (J));
            pragma
              Loop_Invariant
                (for all K in I + 1 .. J =>
                   Before (S, Stops, Result (I), Result (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all R in 1 .. I =>
                (for all J in R + 1 .. Result'Last =>
                   Before (S, Stops, Result (R), Result (J))));
      end loop;
   end Decode;
end BWT_Induced.Suffixes.Fast.Finite;
