package body BWT_Induced.Keys
  with SPARK_Mode
is
   procedure Head_Order (Text : Symbols; A, B : BWT.Rotation; LA, LB : Natural)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      null;
   end Head_Order;

   procedure Equal_Roots (Text : Symbols; A, B : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      null;
   end Equal_Roots;

   procedure Modulo_Period (X : Natural; P : Positive)
   with
     Ghost,
     Pre  => X <= 5 * BWT.Max_Length and then P <= X,
     Post => X mod P = (X - P) mod P;
   procedure Modulo_Period (X : Natural; P : Positive) is
   begin
      pragma Assert (X / P = (X - P) / P + 1);
   end Modulo_Period;

   procedure Shift_Step (R : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       R.Offset < R.Length
       and then R.Length <= BWT.Max_Length
       and then K <= BWT.Max_Length,
     Post => Shift (Shift (R, 1), K) = Shift (R, K + 1);
   procedure Shift_Step (R : BWT.Rotation; K : Natural) is
   begin
      if R.Offset + 1 = R.Length then
         pragma Assert (Shift (R, 1).Offset = 0);
         Modulo_Period (R.Offset + K + 1, R.Length);
         pragma Assert ((R.Offset + K + 1) mod R.Length = K mod R.Length);
      else
         pragma Assert (R.Offset + 1 < R.Length);
         pragma Assert (Shift (R, 1).Offset = R.Offset + 1);
      end if;
   end Shift_Step;

   procedure Current_Phase (Text : Symbols; R : BWT.Rotation) is
   begin
      if R.Offset + 1 = R.Length then
         pragma Assert ((R.Offset + 1) mod R.Length = 0);
      else
         pragma Assert (R.Offset + 1 < R.Length);
      end if;
      pragma Assert (Shift (R, 0) = R);
      pragma Assert (Shift (R, 1) = Model.Next_Rotation (R));
   end Current_Phase;

   procedure Token_Step (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K < BWT.Max_Length,
     Post =>
       Token_Equal (Text, A, B, K + 1)
       = Token_Equal (Text, Shift (A, 1), Shift (B, 1), K)
       and then Token_LE (Text, A, B, K + 1)
                = Token_LE (Text, Shift (A, 1), Shift (B, 1), K);
   procedure Token_Step (Text : Symbols; A, B : BWT.Rotation; K : Natural) is
   begin
      Current_Phase (Text, A);
      Current_Phase (Text, B);
      Model.Letter_Next (Text, A, K);
      Model.Letter_Next (Text, B, K);
      Shift_Step (A, K);
      Shift_Step (A, K + 1);
      Shift_Step (B, K);
      Shift_Step (B, K + 1);
   end Token_Step;

   procedure Equal_Token_Order
     (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K <= BWT.Max_Length
       and then Token_Equal (Text, A, B, K),
     Post => Token_LE (Text, A, B, K);
   procedure Equal_Token_Order
     (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   is null;

   procedure Prepend (Text : Symbols; A, B : BWT.Rotation; LA, LB : Natural) is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Token_Equal);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Token_LE);
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
      NA : constant BWT.Rotation := Shift (A, 1);
      NB : constant BWT.Rotation := Shift (B, 1);
   begin
      for K in 0 .. LA + 1 loop
         if K <= LB + 1
           and then (for all J in 0 .. K - 1 => Token_Equal (Text, A, B, J))
         then
            if K > 0 then
               for J in 0 .. K - 2 loop
                  pragma Assert (Token_Equal (Text, A, B, J + 1));
                  Token_Step (Text, A, B, J);
                  pragma Assert (Token_Equal (Text, NA, NB, J));
                  pragma
                    Loop_Invariant
                      (for all H in 0 .. J => Token_Equal (Text, NA, NB, H));
               end loop;
               Token_Step (Text, A, B, K - 1);
               pragma Assert (Token_LE (Text, NA, NB, K - 1));
            else
               Equal_Token_Order (Text, A, B, 0);
            end if;
            pragma Assert (Token_LE (Text, A, B, K));
         end if;
         pragma
           Loop_Invariant
             (for all H in 0 .. K =>
                (if H <= LB + 1
                   and then (for all J in 0 .. H - 1 =>
                               Token_Equal (Text, A, B, J))
                 then Token_LE (Text, A, B, H)));
      end loop;
   end Prepend;

   procedure Constant_Cycle (Text : Symbols; R : BWT.Rotation)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then Model.LE (Text, R, Model.Next_Rotation (R), 2 * Text'Length)
       and then Model.LE (Text, Model.Next_Rotation (R), R, 2 * Text'Length),
     Post =>
       Model.Equal_Prefix
         (Text, R, (R.First + R.Offset, 1, 0), 2 * Text'Length)
       and then Model.Key_LE (Text, R, (R.First + R.Offset, 1, 0));
   procedure Constant_Cycle (Text : Symbols; R : BWT.Rotation) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Letter);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Key_LE);
      One : constant BWT.Rotation := (R.First + R.Offset, 1, 0);
   begin
      Model.Order_Laws (Text, R, Model.Next_Rotation (R), 2 * Text'Length);
      for K in 0 .. 2 * Text'Length - 1 loop
         if K > 0 then
            Model.Letter_Next (Text, R, K - 1);
            pragma
              Assert
                (Model.Letter (Text, R, K) = Model.Letter (Text, R, K - 1));
         end if;
         pragma
           Loop_Invariant
             (for all J in 0 .. K =>
                Model.Letter (Text, R, J) = Model.Letter (Text, One, J));
      end loop;
      Model.Order_Laws (Text, R, One, 2 * Text'Length);
   end Constant_Cycle;

   procedure Strict_Token_Order (Text : Symbols; A, B : BWT.Rotation)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Token_LE (Text, A, B, 0)
       and then not Token_Equal (Text, A, B, 0),
     Post =>
       Model.Key_LE (Text, A, B)
       and then not Model.LE (Text, B, A, 2 * Text'Length);
   procedure Strict_Token_Order (Text : Symbols; A, B : BWT.Rotation) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Key_LE);
      One : constant BWT.Rotation := (A.First + A.Offset, 1, 0);
   begin
      if Model.Letter (Text, A, 0) < Model.Letter (Text, B, 0) then
         Model.Order_Next (Text, A, B, 2 * Text'Length - 1);
         Model.Order_Next (Text, B, A, 2 * Text'Length - 1);
      else
         Current_Phase (Text, A);
         Current_Phase (Text, B);
         if Phase (Text, A, 0) = 0 then
            Model.Type_Separation (Text, A, B);
         else
            pragma
              Assert (Phase (Text, A, 0) = 1 and then Phase (Text, B, 0) = 2);
            Constant_Cycle (Text, A);
            Model.Letter_Zero (Text, A);
            Model.Letter_Zero (Text, One);
            Model.Singleton_Before_S (Text, One, B);
            Model.Key_Transitive (Text, A, One, B);
            if Model.LE (Text, B, A, 2 * Text'Length) then
               Model.Transitive (Text, B, A, One, 2 * Text'Length);
            end if;
         end if;
      end if;
   end Strict_Token_Order;

   procedure Periodic_Head_Order
     (Text : Symbols; Rows : BWT.Table; P, Q : Positive) is
   begin
      Strict_Token_Order (Text, Rows (P), Rows (Q));
   end Periodic_Head_Order;

   procedure Shift_Advance (R : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       R.Offset < R.Length
       and then R.Length <= BWT.Max_Length
       and then K <= R.Length - R.Offset,
     Post => Shift (Shift (R, K), 1) = Shift (R, K + 1);
   procedure Shift_Advance (R : BWT.Rotation; K : Natural) is
   begin
      if R.Offset + K = R.Length then
         Modulo_Period (R.Offset + K + 1, R.Length);
      else
         pragma Assert (Shift (R, K).Offset = R.Offset + K);
      end if;
   end Shift_Advance;

   procedure Phase_At (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= R.Length - R.Offset,
     Post => Phase (Text, R, K) = Phase (Text, Shift (R, K), 0);
   procedure Phase_At (Text : Symbols; R : BWT.Rotation; K : Natural) is
   begin
      Shift_Advance (R, K);
      Current_Phase (Text, Shift (R, K));
   end Phase_At;

   procedure Letter_At (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= BWT.Max_Length,
     Post => Model.Letter (Text, R, K) = Model.Letter (Text, Shift (R, K), 0);
   procedure Letter_At (Text : Symbols; R : BWT.Rotation; K : Natural) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Letter);
   begin
      null;
   end Letter_At;

   procedure Token_At (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K <= A.Length - A.Offset
       and then K <= B.Length - B.Offset,
     Post =>
       Token_Equal (Text, A, B, K)
       = Token_Equal (Text, Shift (A, K), Shift (B, K), 0)
       and then Token_LE (Text, A, B, K)
                = Token_LE (Text, Shift (A, K), Shift (B, K), 0);
   procedure Token_At (Text : Symbols; A, B : BWT.Rotation; K : Natural) is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Phase);
   begin
      Phase_At (Text, A, K);
      Phase_At (Text, B, K);
      Letter_At (Text, A, K);
      Letter_At (Text, B, K);
   end Token_At;

   procedure Predecessor_Letter (Text : Symbols; R : BWT.Rotation)
   with
     Ghost,
     Pre  => Model.Supported (Text) and then BWT.Valid (R, Text'Length),
     Post =>
       BWT.Previous (Model.Next_Rotation (R)) = R
       and then Model.Letter (Text, Model.Next_Rotation (R), R.Length - 1)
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
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Model.Letter (Text, A, 0) = Model.Letter (Text, B, 0)
       and then Model.LE (Text, A, B, 2 * Text'Length),
     Post => Model.LE (Text, Shift (A, 1), Shift (B, 1), 2 * Text'Length);
   procedure Tail_Order (Text : Symbols; A, B : BWT.Rotation) is
   begin
      Predecessor_Letter (Text, A);
      Predecessor_Letter (Text, B);
      Model.Unprepend (Text, Model.Next_Rotation (A), Model.Next_Rotation (B));
      Current_Phase (Text, A);
      Current_Phase (Text, B);
   end Tail_Order;

   procedure Equal_Token_Tail (Text : Symbols; A, B : BWT.Rotation)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Token_Equal (Text, A, B, 0)
       and then Model.LE (Text, B, A, 2 * Text'Length),
     Post => Model.LE (Text, Shift (B, 1), Shift (A, 1), 2 * Text'Length);
   procedure Equal_Token_Tail (Text : Symbols; A, B : BWT.Rotation) is
   begin
      Tail_Order (Text, B, A);
   end Equal_Token_Tail;

   procedure Prefix_Free
     (Text : Symbols; A, B : BWT.Rotation; LA, LB : Positive)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Good_Slice (Text, A, LA)
       and then Good_Slice (Text, B, LB)
       and then (for all K in 0 .. Natural'Min (LA, LB) =>
                   Token_Equal (Text, A, B, K)),
     Post => LA = LB;
   procedure Prefix_Free
     (Text : Symbols; A, B : BWT.Rotation; LA, LB : Positive)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Phase);
   begin
      if LA < LB then
         pragma
           Assert
             (Phase (Text, B, LA - 1) = 0 and then Phase (Text, B, LA) = 2);
      elsif LB < LA then
         pragma
           Assert
             (Phase (Text, A, LB - 1) = 0 and then Phase (Text, A, LB) = 2);
      end if;
   end Prefix_Free;

   procedure Equal_On_Reverse
     (Text : Symbols; A, B : BWT.Rotation; LA, LB : Positive)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Good_Slice (Text, A, LA)
       and then Good_Slice (Text, B, LB)
       and then Key_LE (Text, A, B, LA, LB)
       and then Model.LE (Text, B, A, 2 * Text'Length),
     Post =>
       LA = LB and then (for all K in 0 .. LA => Token_Equal (Text, A, B, K));
   procedure Equal_On_Reverse
     (Text : Symbols; A, B : BWT.Rotation; LA, LB : Positive)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Token_Equal);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Token_LE);
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      Current_Phase (Text, A);
      Current_Phase (Text, B);
      for K in 0 .. Natural'Min (LA, LB) loop
         pragma
           Loop_Invariant
             (for all J in 0 .. K - 1 => Token_Equal (Text, A, B, J));
         pragma
           Loop_Invariant
             (Model.LE (Text, Shift (B, K), Shift (A, K), 2 * Text'Length));
         Token_At (Text, A, B, K);
         pragma Assert (Token_LE (Text, A, B, K));
         if not Token_Equal (Text, A, B, K) then
            Strict_Token_Order (Text, Shift (A, K), Shift (B, K));
         end if;
         pragma Assert (Token_Equal (Text, A, B, K));
         if K < Natural'Min (LA, LB) then
            Equal_Token_Tail (Text, Shift (A, K), Shift (B, K));
            Shift_Advance (A, K);
            Shift_Advance (B, K);
         end if;
      end loop;
      Prefix_Free (Text, A, B, LA, LB);
   end Equal_On_Reverse;

   procedure Token_Sandwich
     (Text : Symbols; A, B, C : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then BWT.Valid (C, Text'Length)
       and then K <= BWT.Max_Length
       and then Token_Equal (Text, A, C, K)
       and then Token_LE (Text, A, B, K)
       and then Token_LE (Text, B, C, K),
     Post => Token_Equal (Text, A, B, K) and then Token_Equal (Text, B, C, K);
   procedure Token_Sandwich
     (Text : Symbols; A, B, C : BWT.Rotation; K : Natural)
   is null;

   procedure Slice_Interval_Equal
     (Text : Symbols; A, B, C : BWT.Rotation; LA, LB : Positive)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then BWT.Valid (C, Text'Length)
       and then Good_Slice (Text, A, LA)
       and then Good_Slice (Text, B, LB)
       and then Good_Slice (Text, C, LA)
       and then (for all K in 0 .. LA => Token_Equal (Text, A, C, K))
       and then Key_LE (Text, A, B, LA, LB)
       and then Key_LE (Text, B, C, LB, LA),
     Post =>
       LA = LB and then (for all K in 0 .. LA => Token_Equal (Text, A, B, K));
   procedure Slice_Interval_Equal
     (Text : Symbols; A, B, C : BWT.Rotation; LA, LB : Positive)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Token_Equal);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Token_LE);
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      for K in 0 .. Natural'Min (LA, LB) loop
         Token_Sandwich (Text, A, B, C, K);
         pragma
           Loop_Invariant (for all J in 0 .. K => Token_Equal (Text, A, B, J));
         pragma
           Loop_Invariant (for all J in 0 .. K => Token_Equal (Text, B, C, J));
      end loop;
      Prefix_Free (Text, A, B, LA, LB);
   end Slice_Interval_Equal;

   procedure Equal_Token_Letters
     (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K <= BWT.Max_Length
       and then Token_Equal (Text, A, B, K),
     Post => Model.Letter (Text, A, K) = Model.Letter (Text, B, K);
   procedure Equal_Token_Letters
     (Text : Symbols; A, B : BWT.Rotation; K : Natural)
   is null;

   procedure Inside_Letter (Text : Symbols; R : BWT.Rotation; K : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K < R.Length - R.Offset,
     Post => Model.Letter (Text, R, K) = Text (R.First + R.Offset + K);
   procedure Inside_Letter (Text : Symbols; R : BWT.Rotation; K : Natural) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Model.Letter);
   begin
      pragma Assert (R.Offset + K < R.Length);
   end Inside_Letter;

   procedure Same_Raw_Block
     (Text : Symbols; A, B : BWT.Rotation; Length : Positive)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Length <= A.Length - A.Offset
       and then Length <= B.Length - B.Offset
       and then (for all K in 0 .. Length - 1 => Token_Equal (Text, A, B, K)),
     Post =>
       Namer.Same_Block
         (Text, A.First + A.Offset, B.First + B.Offset, Length, Length);
   procedure Same_Raw_Block
     (Text : Symbols; A, B : BWT.Rotation; Length : Positive)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Token_Equal);
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Namer.Same_Block);
   begin
      for K in 0 .. Length - 1 loop
         Equal_Token_Letters (Text, A, B, K);
         Inside_Letter (Text, A, K);
         Inside_Letter (Text, B, K);
         pragma
           Assert
             (Text (A.First + A.Offset + K) = Text (B.First + B.Offset + K));
         pragma
           Loop_Invariant
             (for all J in 0 .. K =>
                Text (A.First + A.Offset + J) = Text (B.First + B.Offset + J));
      end loop;
   end Same_Raw_Block;

   procedure Common_Raw_Block (Text : Symbols; P, Q, R, Length : Positive)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then P in Text'Range
       and then Q in Text'Range
       and then R in Text'Range
       and then Length <= Text'Last - P + 1
       and then Length <= Text'Last - Q + 1
       and then Length <= Text'Last - R + 1
       and then Namer.Same_Block (Text, P, Q, Length, Length)
       and then Namer.Same_Block (Text, P, R, Length, Length),
     Post => Namer.Same_Block (Text, Q, R, Length, Length);
   procedure Common_Raw_Block (Text : Symbols; P, Q, R, Length : Positive) is
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Namer.Same_Block);
   begin
      null;
   end Common_Raw_Block;

   procedure Name_Order
     (Text               : Symbols;
      Rows               : BWT.Table;
      SA, Lengths, Names : Numbers;
      M                  : Natural)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Phase);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Token_Equal);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Token_LE);
   begin
      for I in 1 .. M loop
         for J in 1 .. M loop
            if Names (SA (I)) < Names (SA (J))
              and then Model.LE
                         (Text, Rows (SA (J)), Rows (SA (I)), 2 * Text'Length)
            then
               pragma Assert (I < J);
               Equal_On_Reverse
                 (Text,
                  Rows (SA (I)),
                  Rows (SA (J)),
                  Lengths (SA (I)),
                  Lengths (SA (J)));
               for K in I + 1 .. J loop
                  Slice_Interval_Equal
                    (Text,
                     Rows (SA (I)),
                     Rows (SA (K - 1)),
                     Rows (SA (J)),
                     Lengths (SA (I)),
                     Lengths (SA (K - 1)));
                  Slice_Interval_Equal
                    (Text,
                     Rows (SA (I)),
                     Rows (SA (K)),
                     Rows (SA (J)),
                     Lengths (SA (I)),
                     Lengths (SA (K)));
                  pragma
                    Assert
                      (Rows (SA (I)).First + Rows (SA (I)).Offset = SA (I));
                  pragma
                    Assert
                      (Rows (SA (K - 1)).First + Rows (SA (K - 1)).Offset
                         = SA (K - 1));
                  pragma
                    Assert
                      (Rows (SA (K)).First + Rows (SA (K)).Offset = SA (K));
                  Same_Raw_Block
                    (Text, Rows (SA (I)), Rows (SA (K - 1)), Lengths (SA (I)));
                  Same_Raw_Block
                    (Text, Rows (SA (I)), Rows (SA (K)), Lengths (SA (I)));
                  Common_Raw_Block
                    (Text, SA (I), SA (K - 1), SA (K), Lengths (SA (I)));
                  pragma Assert (Names (SA (K - 1)) = Names (SA (K)));
                  pragma Loop_Invariant (Names (SA (K)) = Names (SA (I)));
               end loop;
               pragma Assert (False);
            end if;
            pragma
              Loop_Invariant
                (for all H in 1 .. J =>
                   (if Names (SA (I)) < Names (SA (H))
                    then
                      not Model.LE
                            (Text,
                             Rows (SA (H)),
                             Rows (SA (I)),
                             2 * Text'Length)));
         end loop;
         pragma
           Loop_Invariant
             (for all G in 1 .. I =>
                (for all H in 1 .. M =>
                   (if Names (SA (G)) < Names (SA (H))
                    then
                      not Model.LE
                            (Text,
                             Rows (SA (H)),
                             Rows (SA (G)),
                             2 * Text'Length))));
      end loop;
   end Name_Order;
end BWT_Induced.Keys;
