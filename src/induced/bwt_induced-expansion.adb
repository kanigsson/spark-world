package body BWT_Induced.Expansion
  with SPARK_Mode
is
   procedure Increasing (Pos : Numbers; I, J : Positive)
   with
     Pre                =>
       Pos'First = 1
       and then I in Pos'Range
       and then J in Pos'Range
       and then I < J
       and then (for all K in 2 .. Pos'Last => Pos (K - 1) < Pos (K)),
     Post               => Pos (I) < Pos (J),
     Subprogram_Variant => (Decreases => J);
   procedure Increasing (Pos : Numbers; I, J : Positive) is
   begin
      if I + 1 < J then
         Increasing (Pos, I, J - 1);
      end if;
   end Increasing;

   procedure Modulo_Period (X : Natural; P : Positive)
   with
     Pre  => X <= 5 * BWT.Max_Length and then P <= X,
     Post => X mod P = (X - P) mod P;
   procedure Modulo_Period (X : Natural; P : Positive) is
   begin
      pragma Assert (X / P = (X - P) / P + 1);
   end Modulo_Period;

   procedure Modulo_Sum (X, Y : Natural; P : Positive)
   with
     Pre                =>
       X <= 3 * BWT.Max_Length and then Y <= 2 * BWT.Max_Length,
     Post               => (X mod P + Y) mod P = (X + Y) mod P,
     Subprogram_Variant => (Decreases => X);
   procedure Modulo_Sum (X, Y : Natural; P : Positive) is
   begin
      if X >= P then
         Modulo_Period (X, P);
         Modulo_Period (X + Y, P);
         Modulo_Sum (X - P, Y, P);
      end if;
   end Modulo_Sum;

   procedure Forward_Compose (R : BWT.Rotation; K, L : Natural)
   with
     Pre  =>
       R.Offset < R.Length
       and then R.Length <= BWT.Max_Length
       and then K <= 2 * BWT.Max_Length
       and then L <= 2 * BWT.Max_Length - K,
     Post => Forward (Forward (R, K), L) = Forward (R, K + L);
   procedure Forward_Compose (R : BWT.Rotation; K, L : Natural) is
   begin
      Modulo_Sum (R.Offset + K, L, R.Length);
   end Forward_Compose;

   procedure Forward_Letter (Text : Symbols; R : BWT.Rotation; K, L : Natural)
   with
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= 2 * BWT.Max_Length
       and then L <= 2 * BWT.Max_Length,
     Post =>
       Model.Letter (Text, Forward (R, K), L) = Model.Letter (Text, R, K + L);
   procedure Forward_Letter (Text : Symbols; R : BWT.Rotation; K, L : Natural)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Letter);
   begin
      Modulo_Sum (R.Offset + K, L, R.Length);
   end Forward_Letter;

   procedure Forward_One (R : BWT.Rotation)
   with
     Pre  => R.Offset < R.Length and then R.Length <= BWT.Max_Length,
     Post =>
       Forward (R, 0) = R
       and then Forward (R, 1) = Model.Next_Rotation (R)
       and then BWT.Previous (Model.Next_Rotation (R)) = R;
   procedure Forward_One (R : BWT.Rotation) is
   begin
      if R.Offset + 1 = R.Length then
         pragma Assert ((R.Offset + 1) mod R.Length = 0);
      else
         pragma Assert (R.Offset + 1 < R.Length);
      end if;
   end Forward_One;

   procedure Predecessor_Letter (Text : Symbols; R : BWT.Rotation)
   with
     Pre  => Model.Supported (Text) and then BWT.Valid (R, Text'Length),
     Post =>
       Model.Letter (Text, Model.Next_Rotation (R), R.Length - 1)
       = Model.Letter (Text, R, 0);
   procedure Predecessor_Letter (Text : Symbols; R : BWT.Rotation) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Letter);
   begin
      if R.Offset + 1 < R.Length then
         Modulo_Period (R.Offset + R.Length, R.Length);
      end if;
   end Predecessor_Letter;

   procedure Tail_Order (Text : Symbols; A, B : BWT.Rotation)
   with
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Model.Letter (Text, A, 0) = Model.Letter (Text, B, 0)
       and then Model.LE (Text, A, B, 2 * Text'Length),
     Post => Model.LE (Text, Forward (A, 1), Forward (B, 1), 2 * Text'Length);
   procedure Tail_Order (Text : Symbols; A, B : BWT.Rotation) is
   begin
      Forward_One (A);
      Forward_One (B);
      Predecessor_Letter (Text, A);
      Predecessor_Letter (Text, B);
      Model.Unprepend (Text, Model.Next_Rotation (A), Model.Next_Rotation (B));
   end Tail_Order;

   procedure Block_Step
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I : Positive)
   is
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
      F       : constant Positive := Reduced (I).First;
      Last    : constant Positive := F + Reduced (I).Length - 1;
      P       : constant Positive := Pos (I);
   begin
      pragma Assert (Reduced (F).Offset = 0 and then E (F) = Last);
      pragma Assert (Rows (P).First = Pos (F));
      if I < Last then
         pragma Assert (Rows (Pos (I + 1)).First = Rows (P).First);
         pragma Assert (Rows (Pos (I + 1)).Length = Rows (P).Length);
         pragma
           Assert
             (Rows (P).Offset + Span (Text, Rows, Pos, I)
                = Rows (Pos (I + 1)).Offset);
      else
         if I < D'Last then
            pragma Assert (Reduced (I + 1).Offset = 0 and then E (I + 1) > 0);
            pragma Assert (Rows (Pos (I + 1)).Offset = 0);
            Increasing (Pos, F, I + 1);
            pragma Assert (Rows (Pos (I + 1)).First /= Rows (P).First);
         end if;
         pragma
           Assert
             (Span (Text, Rows, Pos, I) = Rows (P).Length - Rows (P).Offset);
         pragma
           Assert
             (Rows (Pos (F)).Offset = 0
                and then Rows (Pos (F)).Length = Rows (P).Length);
      end if;
   end Block_Step;
   procedure Position_Bounds
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Mapped (Text, Rows, D, E, Pos),
     Post =>
       D'Length <= Text'Length
       and then (for all I in Pos'Range => Pos (I) >= I);
   procedure Position_Bounds
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers) is
   begin
      for I in Pos'Range loop
         pragma Loop_Invariant (for all J in 1 .. I => Pos (J) >= J);
      end loop;
      if D'Length > 0 then
         pragma Assert (Pos (Pos'Last) >= D'Length);
         pragma Assert (Pos (Pos'Last) <= Text'Length);
      end if;
   end Position_Bounds;

   procedure Numeric_At (D, E : Numbers; I : Positive; K : Natural)
   with
     Pre  =>
       Number_Cycles.Supported (D)
       and then Factors.Shape (E)
       and then E'Length = D'Length
       and then I in D'Range
       and then K <= 2 * BWT.Max_Length,
     Post =>
       Number_Cycles.Letter (D, Factors.Rows_Of (E) (I), K)
       = D (Numeric_Index (E, I, K));
   procedure Numeric_At (D, E : Numbers; I : Positive; K : Natural) is
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Number_Cycles.Letter);
   begin
      null;
   end Numeric_At;

   procedure Numeric_Step (E : Numbers; I : Positive; K : Natural)
   with
     Pre  =>
       Factors.Shape (E) and then I in E'Range and then K < 2 * BWT.Max_Length,
     Post =>
       Numeric_Index (E, I, K + 1) = Next_Index (E, Numeric_Index (E, I, K));
   procedure Numeric_Step (E : Numbers; I : Positive; K : Natural) is
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
      R       : constant BWT.Rotation := Reduced (I);
      Q       : constant Positive := Numeric_Index (E, I, K);
   begin
      pragma Assert (Q in R.First .. R.First + R.Length - 1);
      pragma
        Assert
          (Reduced (Q).First = R.First and then Reduced (Q).Length = R.Length);
      pragma Assert (Reduced (Q).Offset = (R.Offset + K) mod R.Length);
      Modulo_Sum (R.Offset + K, 1, R.Length);
      if Reduced (Q).Offset + 1 = R.Length then
         pragma Assert (((R.Offset + K) mod R.Length + 1) mod R.Length = 0);
      else
         pragma
           Assert
             (((R.Offset + K) mod R.Length + 1) mod R.Length
                = Reduced (Q).Offset + 1);
      end if;
   end Numeric_Step;

   procedure Strip_Block
     (Text : Symbols; A, B : BWT.Rotation; Length : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Length <= BWT.Max_Length
       and then (for all K in 0 .. Length - 1 =>
                   Model.Letter (Text, A, K) = Model.Letter (Text, B, K))
       and then Model.LE (Text, B, A, 2 * Text'Length),
     Post =>
       Model.LE
         (Text, Forward (B, Length), Forward (A, Length), 2 * Text'Length);
   procedure Strip_Block
     (Text : Symbols; A, B : BWT.Rotation; Length : Positive) is
   begin
      Forward_One (A);
      Forward_One (B);
      for K in 0 .. Length - 1 loop
         pragma
           Loop_Invariant
             (Model.LE
                (Text, Forward (B, K), Forward (A, K), 2 * Text'Length));
         Forward_Letter (Text, A, K, 0);
         Forward_Letter (Text, B, K, 0);
         Tail_Order (Text, Forward (B, K), Forward (A, K));
         Forward_Compose (A, K, 1);
         Forward_Compose (B, K, 1);
      end loop;
   end Strip_Block;

   procedure Matching_Blocks
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos)
       and then I in D'Range
       and then J in D'Range
       and then D (I) = D (J),
     Post =>
       Span (Text, Rows, Pos, I) = Span (Text, Rows, Pos, J)
       and then (for all K in 0 .. Span (Text, Rows, Pos, I) - 1 =>
                   Model.Letter (Text, Rows (Pos (I)), K)
                   = Model.Letter (Text, Rows (Pos (J)), K));
   procedure Matching_Blocks
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   is null;

   procedure Strict_Ranks
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos)
       and then I in D'Range
       and then J in D'Range
       and then D (I) < D (J),
     Post =>
       not Model.LE (Text, Rows (Pos (J)), Rows (Pos (I)), 2 * Text'Length);
   procedure Strict_Ranks
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   is null;

   procedure Numeric_Zero (E : Numbers; I : Positive)
   with
     Pre  => Factors.Shape (E) and then I in E'Range,
     Post => Numeric_Index (E, I, 0) = I;
   procedure Numeric_Zero (E : Numbers; I : Positive) is null;

   procedure Ordered_Letter (D : Numbers; A, B : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Number_Cycles.Supported (D)
       and then BWT.Valid (A, D'Length)
       and then BWT.Valid (B, D'Length)
       and then K < 2 * D'Length
       and then Number_Cycles.LE (D, A, B, 2 * D'Length)
       and then Number_Cycles.Equal_Prefix (D, A, B, K),
     Post => Number_Cycles.Letter (D, A, K) <= Number_Cycles.Letter (D, B, K);
   procedure Ordered_Letter (D : Numbers; A, B : BWT.Rotation; K : Natural) is
   begin
      Number_Cycles.Prefix_Order (D, A, B, K + 1, 2 * D'Length);
   end Ordered_Letter;

   procedure Equal_Numeric_Letter
     (D : Numbers; A, B : BWT.Rotation; K, Size : Natural)
   with
     Pre  =>
       Number_Cycles.Supported (D)
       and then BWT.Valid (A, D'Length)
       and then BWT.Valid (B, D'Length)
       and then Size <= 4 * BWT.Max_Length
       and then K < Size
       and then Number_Cycles.Equal_Prefix (D, A, B, Size),
     Post => Number_Cycles.Letter (D, A, K) = Number_Cycles.Letter (D, B, K);
   procedure Equal_Numeric_Letter
     (D : Numbers; A, B : BWT.Rotation; K, Size : Natural) is
   begin
      Number_Cycles.Order_Laws (D, A, B, Size);
      Number_Cycles.Prefix_Order (D, A, B, K + 1, Size);
   end Equal_Numeric_Letter;

   procedure Strict_Transfer
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos)
       and then I in D'Range
       and then J in D'Range
       and then not Number_Cycles.LE
                      (D,
                       Factors.Rows_Of (E) (J),
                       Factors.Rows_Of (E) (I),
                       2 * D'Length),
     Post =>
       not Model.LE (Text, Rows (Pos (J)), Rows (Pos (I)), 2 * Text'Length)
       and then Model.LE
                  (Text, Rows (Pos (I)), Rows (Pos (J)), 2 * Text'Length);
   procedure Strict_Transfer
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Equal_Blocks);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
      A       : Positive := I;
      B       : Positive := J;
   begin
      Numeric_Zero (E, I);
      Numeric_Zero (E, J);
      Number_Cycles.Order_Laws (D, Reduced (I), Reduced (J), 2 * D'Length);
      if Model.LE (Text, Rows (Pos (J)), Rows (Pos (I)), 2 * Text'Length) then
         for K in 0 .. 2 * D'Length - 1 loop
            pragma
              Loop_Invariant
                (A = Numeric_Index (E, I, K)
                   and then B = Numeric_Index (E, J, K));
            pragma
              Loop_Invariant
                (Model.LE
                   (Text, Rows (Pos (B)), Rows (Pos (A)), 2 * Text'Length));
            pragma
              Loop_Invariant
                (Number_Cycles.Equal_Prefix (D, Reduced (I), Reduced (J), K));
            Numeric_At (D, E, I, K);
            Numeric_At (D, E, J, K);
            Ordered_Letter (D, Reduced (I), Reduced (J), K);
            if D (A) /= D (B) then
               pragma Assert (D (A) < D (B));
               Strict_Ranks (Text, Rows, D, E, Pos, A, B);
               pragma Assert (False);
            end if;
            pragma
              Assert
                (Number_Cycles.Equal_Prefix
                   (D, Reduced (I), Reduced (J), K + 1));
            Matching_Blocks (Text, Rows, D, E, Pos, A, B);
            Block_Step (Text, Rows, D, E, Pos, A);
            Block_Step (Text, Rows, D, E, Pos, B);
            Strip_Block
              (Text,
               Rows (Pos (A)),
               Rows (Pos (B)),
               Span (Text, Rows, Pos, A));
            Numeric_Step (E, I, K);
            Numeric_Step (E, J, K);
            A := Next_Index (E, A);
            B := Next_Index (E, B);
         end loop;
         pragma Assert (False);
      end if;
      Model.Order_Laws (Text, Rows (Pos (I)), Rows (Pos (J)), 2 * Text'Length);
   end Strict_Transfer;

   procedure Equal_Transfer
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos)
       and then I in D'Range
       and then J in D'Range
       and then Number_Cycles.Equal_Prefix
                  (D,
                   Factors.Rows_Of (E) (I),
                   Factors.Rows_Of (E) (J),
                   2 * D'Length),
     Post =>
       Model.Equal_Prefix
         (Text, Rows (Pos (I)), Rows (Pos (J)), 2 * Text'Length);
   procedure Equal_Transfer
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Forward);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Numeric_Index);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Equal_Blocks);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
      RI      : constant BWT.Rotation := Rows (Pos (I));
      RJ      : constant BWT.Rotation := Rows (Pos (J));
      A       : Positive := I;
      B       : Positive := J;
      H       : Natural := 0;
      O       : Natural := 0;
   begin
      Numeric_Zero (E, I);
      Numeric_Zero (E, J);
      Position_Bounds (Text, Rows, D, E, Pos);
      Number_Cycles.Order_Laws (D, Reduced (I), Reduced (J), 2 * D'Length);
      Number_Cycles.Prefix_Order
        (D,
         Reduced (I),
         Reduced (J),
         Reduced (I).Length + Reduced (J).Length,
         2 * D'Length);
      Number_Cycles.Extend_Equality
        (D, Reduced (I), Reduced (J), 2 * Text'Length);
      Forward_One (RI);
      Forward_One (RJ);
      for K in 0 .. 2 * Text'Length - 1 loop
         pragma Loop_Invariant (H <= K);
         pragma
           Loop_Invariant
             (A = Numeric_Index (E, I, H)
                and then B = Numeric_Index (E, J, H));
         pragma
           Loop_Invariant
             (O < Span (Text, Rows, Pos, A)
                and then O < Span (Text, Rows, Pos, B));
         pragma
           Loop_Invariant
             (Forward (RI, K) = Forward (Rows (Pos (A)), O)
                and then Forward (RJ, K) = Forward (Rows (Pos (B)), O));
         pragma Loop_Invariant (Model.Equal_Prefix (Text, RI, RJ, K));
         Numeric_At (D, E, I, H);
         Numeric_At (D, E, J, H);
         Equal_Numeric_Letter
           (D, Reduced (I), Reduced (J), H, 2 * Text'Length);
         pragma Assert (D (A) = D (B));
         Matching_Blocks (Text, Rows, D, E, Pos, A, B);
         Block_Step (Text, Rows, D, E, Pos, A);
         Block_Step (Text, Rows, D, E, Pos, B);
         Forward_Letter (Text, RI, K, 0);
         Forward_Letter (Text, RJ, K, 0);
         Forward_Letter (Text, Rows (Pos (A)), O, 0);
         Forward_Letter (Text, Rows (Pos (B)), O, 0);
         pragma
           Assert (Model.Letter (Text, RI, K) = Model.Letter (Text, RJ, K));
         pragma Assert (Model.Equal_Prefix (Text, RI, RJ, K + 1));
         Forward_Compose (RI, K, 1);
         Forward_Compose (RJ, K, 1);
         Forward_Compose (Rows (Pos (A)), O, 1);
         Forward_Compose (Rows (Pos (B)), O, 1);
         pragma Assert (Forward (RI, K + 1) = Forward (Rows (Pos (A)), O + 1));
         pragma Assert (Forward (RJ, K + 1) = Forward (Rows (Pos (B)), O + 1));
         if O + 1 < Span (Text, Rows, Pos, A) then
            O := O + 1;
         else
            pragma Assert (O + 1 = Span (Text, Rows, Pos, A));
            pragma
              Assert (Forward (RI, K + 1) = Rows (Pos (Next_Index (E, A))));
            pragma
              Assert (Forward (RJ, K + 1) = Rows (Pos (Next_Index (E, B))));
            Numeric_Step (E, I, H);
            Numeric_Step (E, J, H);
            A := Next_Index (E, A);
            B := Next_Index (E, B);
            H := H + 1;
            O := 0;
            Forward_One (Rows (Pos (A)));
            Forward_One (Rows (Pos (B)));
         end if;
      end loop;
   end Equal_Transfer;

   procedure Compare
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Equal_Blocks);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Key_LE);
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Number_Cycles.Key_LE);
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
   begin
      Number_Cycles.Order_Laws (D, Reduced (I), Reduced (J), 2 * D'Length);
      if not Number_Cycles.LE (D, Reduced (J), Reduced (I), 2 * D'Length) then
         Strict_Transfer (Text, Rows, D, E, Pos, I, J);
      elsif not Number_Cycles.LE (D, Reduced (I), Reduced (J), 2 * D'Length)
      then
         Strict_Transfer (Text, Rows, D, E, Pos, J, I);
      else
         Equal_Transfer (Text, Rows, D, E, Pos, I, J);
      end if;
      Model.Order_Laws (Text, Rows (Pos (I)), Rows (Pos (J)), 2 * Text'Length);
      if I < J then
         Increasing (Pos, I, J);
      elsif J < I then
         Increasing (Pos, J, I);
      end if;
      pragma Assert ((I >= J) = (Pos (I) >= Pos (J)));
      pragma
        Assert
          (BWT.Tie_LE (Reduced (I), Reduced (J), BWT.Later_First)
             = BWT.Tie_LE (Rows (Pos (I)), Rows (Pos (J)), BWT.Later_First));
   end Compare;

   procedure Factor_Start
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Mapped (Text, Rows, D, E, Pos)
       and then I in D'Range,
     Post =>
       Rows (Pos (Factors.Rows_Of (E) (I).First)).Offset = 0
       and then Rows (Pos (I)).First = Pos (Factors.Rows_Of (E) (I).First)
       and then Rows (Pos (Factors.Rows_Of (E) (I).First)).Length
                = Rows (Pos (I)).Length
       and then Factors.Rows_Of (E) (Factors.Rows_Of (E) (I).First)
                = (Factors.Rows_Of (E) (I).First,
                   Factors.Rows_Of (E) (I).Length,
                   0);
   procedure Factor_Start
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I : Positive)
   is
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
      F       : constant Positive := Reduced (I).First;
   begin
      pragma
        Assert
          (Reduced (F).Offset = 0 and then E (F) = F + Reduced (I).Length - 1);
      pragma Assert (Rows (Pos (I)).First = Pos (F));
   end Factor_Start;

   procedure Reduced_Factors
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Equal_Blocks);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
   begin
      for I in D'Range loop
         if Reduced (I).Offset > 0 then
            declare
               F : constant Positive := Reduced (I).First;
            begin
               Factor_Start (Text, Rows, D, E, Pos, I);
               Increasing (Pos, F, I);
               pragma Assert (Rows (Pos (I)).Offset > 0);
               Compare (Text, Rows, D, E, Pos, I, F);
               pragma
                 Assert
                   (not Number_Cycles.LE
                          (D, Reduced (I), Reduced (F), 2 * D'Length));
            end;
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if Reduced (J).Offset > 0
                 then
                   not Number_Cycles.LE
                         (D,
                          Reduced (J),
                          (Reduced (J).First, Reduced (J).Length, 0),
                          2 * D'Length)));
      end loop;
      for I in 2 .. D'Last loop
         if Reduced (I).Offset = 0 then
            declare
               F : constant Positive := Reduced (I - 1).First;
            begin
               Factor_Start (Text, Rows, D, E, Pos, I);
               Factor_Start (Text, Rows, D, E, Pos, I - 1);
               Increasing (Pos, F, I);
               Model.Factor_Chain (Text, Rows, Pos (F), Pos (I));
               Compare (Text, Rows, D, E, Pos, I, F);
               pragma
                 Assert
                   (Number_Cycles.LE
                      (D, Reduced (I), Reduced (F), 2 * D'Length));
            end;
         end if;
         pragma
           Loop_Invariant
             (for all J in 2 .. I =>
                (if Reduced (J).Offset = 0
                 then
                   Number_Cycles.LE
                     (D,
                      Reduced (J),
                      (Reduced (J - 1).First, Reduced (J - 1).Length, 0),
                      2 * D'Length)));
      end loop;
   end Reduced_Factors;

   procedure Compare_Row
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos)
       and then I in D'Range,
     Post =>
       (for all J in D'Range =>
          Number_Cycles.Key_LE
            (D, Factors.Rows_Of (E) (I), Factors.Rows_Of (E) (J))
          = Model.Key_LE (Text, Rows (Pos (I)), Rows (Pos (J))));
   procedure Compare_Row
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I : Positive)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Equal_Blocks);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
   begin
      for J in D'Range loop
         Compare (Text, Rows, D, E, Pos, I, J);
         pragma
           Loop_Invariant
             (for all K in 1 .. J =>
                Number_Cycles.Key_LE (D, Reduced (I), Reduced (K))
                = Model.Key_LE (Text, Rows (Pos (I)), Rows (Pos (K))));
      end loop;
   end Compare_Row;

   procedure Compare_All
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Equal_Blocks);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
      Reduced : constant BWT.Table := Factors.Rows_Of (E);
   begin
      for I in D'Range loop
         Compare_Row (Text, Rows, D, E, Pos, I);
         pragma
           Loop_Invariant
             (for all H in 1 .. I =>
                (for all K in D'Range =>
                   Number_Cycles.Key_LE (D, Reduced (H), Reduced (K))
                   = Model.Key_LE (Text, Rows (Pos (H)), Rows (Pos (K)))));
      end loop;
   end Compare_All;
end BWT_Induced.Expansion;
