package body BWT_Induced.Suffixes.Fast.Prefixes
  with SPARK_Mode
is
   procedure Concatenate
     (Text : Numbers; A, B : Positive; Width, Extra : Natural) is
   begin
      if Width > 0
        and then A /= B
        and then A <= Text'Last
        and then B <= Text'Last
        and then Text (A) = Text (B)
      then
         Concatenate (Text, A + 1, B + 1, Width - 1, Extra);
      end if;
   end Concatenate;

   procedure Decided_Prefix (Text : Numbers; A, B : Positive; Width : Natural)
   is
   begin
      if Width > 0
        and then A /= B
        and then A <= Text'Last
        and then B <= Text'Last
        and then Text (A) = Text (B)
      then
         Decided_Prefix (Text, A + 1, B + 1, Width - 1);
      end if;
   end Decided_Prefix;

   procedure Full_Prefix (Text : Numbers; A, B : Positive; Width : Natural) is
   begin
      if A /= B
        and then A <= Text'Last
        and then B <= Text'Last
        and then Text (A) = Text (B)
      then
         Full_Prefix (Text, A + 1, B + 1, Width - 1);
      end if;
   end Full_Prefix;

   procedure Double_Keys (Text : Numbers; Rank : Slots; A, B, Width : Positive)
   is
      P : constant Positive := After (Text, A, Width);
      Q : constant Positive := After (Text, B, Width);
   begin
      Concatenate (Text, A, B, Width, Width);
      if P <= Text'Last and then Q <= Text'Last then
         pragma
           Assert
             (Numeric_Order (Rank (P), Rank (Q)) = Prefix (Text, P, Q, Width));
      end if;
   end Double_Keys;
end BWT_Induced.Suffixes.Fast.Prefixes;
