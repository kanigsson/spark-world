package body BWT_Induced.Suffixes.Fast.Order
  with SPARK_Mode
is
   procedure Finite_Order (Text : Numbers; A, B : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Finite_LE);
      Limit : constant Natural := Text'Last - Positive'Max (A, B) + 1;
   begin
      if Compare (Text, A, B) = Greater then
         for H in 0 .. Limit loop
            pragma Loop_Invariant (Finite_Common (Text, A, B, H));
            pragma Loop_Invariant (Compare (Text, A + H, B + H) = Greater);
            if End_Key (Text, A + H) /= End_Key (Text, B + H) then
               pragma Assert (End_Key (Text, A + H) > End_Key (Text, B + H));
               pragma Assert (not Finite_LE (Text, A, B));
               return;
            end if;
         end loop;
      else
         for H in 0 .. Limit loop
            if H > 0 and then Finite_Common (Text, A, B, H) then
               pragma Assert (Finite_Common (Text, A, B, H - 1));
               pragma Assert (Text (A + (H - 1)) = Text (B + (H - 1)));
            end if;
            pragma
              Loop_Invariant
                (if Finite_Common (Text, A, B, H)
                   then Compare (Text, A + H, B + H) /= Greater);
            pragma
              Loop_Invariant
                (for all K in 0 .. H =>
                   (if Finite_Common (Text, A, B, K)
                    then End_Key (Text, A + K) <= End_Key (Text, B + K)));
         end loop;
      end if;
   end Finite_Order;

   procedure Class_Order (Text : Numbers; P : Positive) is
   begin
      if P < Text'Last then
         Class_Order (Text, P + 1);
      end if;
   end Class_Order;

   procedure Reverse_Order (Text : Numbers; A, B : Positive) is
   begin
      if A /= B
        and then A <= Text'Last
        and then B <= Text'Last
        and then Text (A) = Text (B)
      then
         Reverse_Order (Text, A + 1, B + 1);
      end if;
   end Reverse_Order;

   procedure Transitive (Text : Numbers; A, B, C : Positive) is
   begin
      if A /= B
        and then B /= C
        and then A /= C
        and then A <= Text'Last
        and then B <= Text'Last
        and then C <= Text'Last
        and then Text (A) = Text (B)
        and then Text (B) = Text (C)
      then
         Transitive (Text, A + 1, B + 1, C + 1);
      end if;
   end Transitive;

   procedure Phase_Order (Text : Numbers; A, B : Positive) is
   begin
      pragma Assert (A /= B and then B < Text'Last);
      if A < Text'Last
        and then Text (A + 1) = Text (A)
        and then Text (B + 1) = Text (B)
      then
         Phase_Order (Text, A + 1, B + 1);
      end if;
   end Phase_Order;

   procedure Fragment_Reverse
     (Text : Numbers; A, B : Positive; Incoming_L : Boolean) is
   begin
      if A /= B
        and then A <= Text'Last
        and then B <= Text'Last
        and then Text (A) = Text (B)
        and then Finite.L_Type (Text, A) = Finite.L_Type (Text, B)
        and then (not Incoming_L or else Finite.L_Type (Text, A))
      then
         Fragment_Reverse (Text, A + 1, B + 1, Finite.L_Type (Text, A));
      end if;
   end Fragment_Reverse;

   procedure Fragment_Transitive
     (Text : Numbers; A, B, C : Positive; Incoming_L : Boolean) is
   begin
      if A /= B
        and then B /= C
        and then A <= Text'Last
        and then B <= Text'Last
        and then C <= Text'Last
        and then Text (A) = Text (B)
        and then Text (B) = Text (C)
        and then Finite.L_Type (Text, A) = Finite.L_Type (Text, B)
        and then Finite.L_Type (Text, B) = Finite.L_Type (Text, C)
        and then (not Incoming_L or else Finite.L_Type (Text, A))
      then
         Fragment_Transitive
           (Text, A + 1, B + 1, C + 1, Finite.L_Type (Text, A));
      end if;
   end Fragment_Transitive;

   procedure Block_Order
     (Text : Numbers; A, B : Positive; Incoming_L : Boolean) is
   begin
      if A /= B
        and then A <= Text'Last
        and then B <= Text'Last
        and then Text (A) = Text (B)
      then
         if Finite.L_Type (Text, A) /= Finite.L_Type (Text, B) then
            if Finite.L_Type (Text, A) then
               Phase_Order (Text, A, B);
            else
               Phase_Order (Text, B, A);
               Reverse_Order (Text, A, B);
            end if;
         elsif not Incoming_L or else Finite.L_Type (Text, A) then
            Block_Order (Text, A + 1, B + 1, Finite.L_Type (Text, A));
         end if;
      end if;
   end Block_Order;

   procedure Seek_Endpoint (Text : Numbers; Pos : Slots; P, I : Positive)
   with
     Pre                =>
       Word (Text)
       and then Finite.Landmarks (Text, Pos)
       and then P in 2 .. Text'Last + 1
       and then I <= Pos'Last + 1
       and then I = Pos'Last - Finite.Seeds (Text, P) + 1,
     Post               =>
       Endpoint (Text, P, Finite.L_Type (Text, P - 1))
       = Original_Position (Text, Pos, I),
     Subprogram_Variant => (Decreases => Text'Last - P)
   is
   begin
      if P <= Text'Last and then not Finite.Seed (Text, P) then
         Seek_Endpoint (Text, Pos, P + 1, I);
      end if;
   end Seek_Endpoint;

   procedure Next_Endpoint (Text : Numbers; Pos : Slots; I : Positive) is
   begin
      Seek_Endpoint (Text, Pos, Pos (I) + 1, I + 1);
   end Next_Endpoint;

   procedure Reduce_Order
     (Text : Numbers; Pos : Slots; Names : Numbers; I, J : Positive) is
   begin
      if I <= Pos'Last and then J <= Pos'Last and then I /= J then
         Block_Order (Text, Pos (I), Pos (J), False);
         pragma
           Assert
             (Fragment (Text, Pos (I), Pos (J), False)
                = (if Names (I) < Names (J)
                   then Less
                   elsif Names (I) > Names (J)
                   then Greater
                   else Equal));
         if Names (I) = Names (J) then
            Next_Endpoint (Text, Pos, I);
            Next_Endpoint (Text, Pos, J);
            Reduce_Order (Text, Pos, Names, I + 1, J + 1);
         end if;
      end if;
   end Reduce_Order;
end BWT_Induced.Suffixes.Fast.Order;
