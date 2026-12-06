package body Text_Lines
  with SPARK_Mode
is
   function Next_End (Text : String; Before : Natural) return Natural is
      P : Positive := Before + 1;
   begin
      while P < Text'Last and then Text (P) /= ASCII.LF loop
         pragma Loop_Invariant (P in Before + 1 .. Text'Last);
         pragma
           Loop_Invariant
             (for all I in Before + 1 .. P - 1 => Text (I) /= ASCII.LF);
         pragma Loop_Variant (Increases => P);
         P := P + 1;
      end loop;
      return P;
   end Next_End;

   function Line_Count (Text : String) return Natural is
      P : Natural := Text'First - 1;
      N : Natural := 0;
   begin
      while P < Text'Last loop
         pragma
           Loop_Invariant
             (P in Text'First - 1 .. Text'First - 1 + Text'Length);
         pragma
           Loop_Invariant
             (N = Remaining (Text, Text'First - 1) - Remaining (Text, P));
         pragma Loop_Variant (Increases => P);
         P := Next_End (Text, P);
         N := N + 1;
      end loop;
      return N;
   end Line_Count;

   procedure Split (Text : String; Ends : out Boundaries) is
   begin
      Ends := [others => Text'First - 1];
      for I in 1 .. Ends'Last loop
         pragma Assert (Remaining (Text, Ends (I - 1)) = Ends'Last - I + 1);
         pragma Assert (Ends (I - 1) < Text'Last);
         Ends (I) := Next_End (Text, Ends (I - 1));
         pragma Loop_Invariant (Ends (0) = Text'First - 1);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                J <= Ends (J)
                and then Ends (J - 1) < Ends (J)
                and then Ends (J) <= Text'Last
                and then (J = Ends'Last or else Text (Ends (J)) = ASCII.LF));
         pragma
           Loop_Invariant
             (Ends (I) in Text'First - 1 .. Text'First - 1 + Text'Length);
         pragma Loop_Invariant (Remaining (Text, Ends (I)) = Ends'Last - I);
         pragma
           Loop_Invariant
             (for all J in 0 .. I - 1 =>
                Ends (J) in Text'First - 1 .. Text'Last - 1);
         pragma
           Loop_Invariant
             (for all J in 1 .. I => Ends (J) = Next_End (Text, Ends (J - 1)));
      end loop;
   end Split;
end Text_Lines;
