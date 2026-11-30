package body BWT_Induced.Cycles
  with SPARK_Mode
is
   procedure Order_Laws (Text : Symbols; A, B : BWT.Rotation; Size : Natural)
   is
   begin
      if Size > 0 then
         Order_Laws (Text, A, B, Size - 1);
      end if;
   end Order_Laws;

   procedure Prefix_Order
     (Text : Symbols; A, B : BWT.Rotation; Short, Long : Natural) is
   begin
      if Short < Long then
         Prefix_Order (Text, A, B, Short, Long - 1);
      end if;
   end Prefix_Order;

   procedure Transitive
     (Text : Symbols; A, B, C : BWT.Rotation; Size : Natural) is
   begin
      if Size > 0 then
         Transitive (Text, A, B, C, Size - 1);
      end if;
   end Transitive;

   procedure Key_Transitive (Text : Symbols; A, B, C : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      Transitive (Text, A, B, C, 2 * Text'Length);
   end Key_Transitive;

   procedure Key_Total (Text : Symbols; A, B : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Key_LE);
   begin
      Order_Laws (Text, A, B, 2 * Text'Length);
   end Key_Total;
   procedure Modulo_Period (X : Natural; P : Positive)
   with
     Pre  => X <= 5 * BWT.Max_Length and then P <= X,
     Post => X mod P = (X - P) mod P;

   procedure Modulo_Period (X : Natural; P : Positive) is
   begin
      pragma Assert (X / P = (X - P) / P + 1);
   end Modulo_Period;

   procedure Letter_Zero (Text : Symbols; R : BWT.Rotation) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      null;
   end Letter_Zero;

   procedure Letter_Next (Text : Symbols; R : BWT.Rotation; K : Natural) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      if R.Offset + 1 = R.Length then
         Modulo_Period (R.Offset + K + 1, R.Length);
      end if;
   end Letter_Next;

   procedure Order_Next (Text : Symbols; A, B : BWT.Rotation; K : Natural) is
      NA : constant BWT.Rotation := Next_Rotation (A);
      NB : constant BWT.Rotation := Next_Rotation (B);
   begin
      for J in 0 .. K loop
         pragma
           Loop_Invariant
             (Equal_Prefix (Text, A, B, J + 1)
                = (Letter (Text, A, 0) = Letter (Text, B, 0)
                   and then Equal_Prefix (Text, NA, NB, J))
                and then LE (Text, A, B, J + 1)
                         = (Letter (Text, A, 0) < Letter (Text, B, 0)
                            or else (Letter (Text, A, 0) = Letter (Text, B, 0)
                                     and then LE (Text, NA, NB, J))));
         if J < K then
            Letter_Next (Text, A, J);
            Letter_Next (Text, B, J);
         end if;
      end loop;
   end Order_Next;

   procedure Period (Text : Symbols; A : BWT.Rotation; K : Natural)
   with
     Pre  =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then K in A.Length .. 4 * BWT.Max_Length,
     Post => Letter (Text, A, K) = Letter (Text, A, K - A.Length);

   procedure Period (Text : Symbols; A : BWT.Rotation; K : Natural) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Letter);
   begin
      Modulo_Period (A.Offset + K, A.Length);
   end Period;

   procedure Prefix_Letter
     (Text : Symbols; A, B : BWT.Rotation; Size, K : Natural)
   with
     Pre                =>
       Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Size <= 4 * BWT.Max_Length
       and then K < Size
       and then Equal_Prefix (Text, A, B, Size),
     Post               => Letter (Text, A, K) = Letter (Text, B, K),
     Subprogram_Variant => (Decreases => Size);

   procedure Prefix_Letter
     (Text : Symbols; A, B : BWT.Rotation; Size, K : Natural) is
   begin
      if K + 1 < Size then
         Prefix_Letter (Text, A, B, Size - 1, K);
      end if;
   end Prefix_Letter;

   procedure Same_Length_Extend
     (Text : Symbols; A, B : BWT.Rotation; H, Size : Natural) is
   begin
      if Size <= H then
         Order_Laws (Text, A, B, H);
         Prefix_Order (Text, A, B, Size, H);
      else
         for K in H .. Size - 1 loop
            pragma Loop_Invariant (Equal_Prefix (Text, A, B, K));
            Period (Text, A, K);
            Period (Text, B, K);
            Prefix_Letter (Text, A, B, K, K - A.Length);
         end loop;
      end if;
   end Same_Length_Extend;

   procedure Adjacent_Order (Text : Symbols; A : BWT.Rotation) is
      B : constant BWT.Rotation := Next_Rotation (A);
      C : constant BWT.Rotation := Next_Rotation (B);
      H : constant Natural := 2 * Text'Length;
   begin
      Order_Next (Text, A, B, H - 1);
      if Equal_Prefix (Text, B, C, H - 1) then
         Same_Length_Extend (Text, B, C, H - 1, H);
      end if;
   end Adjacent_Order;
   procedure Count_Successor (Text : Symbols; Bound, Size : Natural) is
   begin
      if Size > 0 then
         Count_Successor (Text, Bound, Size - 1);
      end if;
   end Count_Successor;

   procedure Count_Alphabet
     (Text : Symbols; Alphabet : Positive; Size : Natural) is
   begin
      if Size > 0 then
         Count_Alphabet (Text, Alphabet, Size - 1);
      end if;
   end Count_Alphabet;
end BWT_Induced.Cycles;
