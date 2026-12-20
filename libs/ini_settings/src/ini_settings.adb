package body Ini_Settings
  with SPARK_Mode
is
   function Trim (Source : String; Field : Span) return Span is
      First : Natural := Field.Offset;
      Stop  : Natural := Field.Offset + Field.Length;
   begin
      while First < Stop and then Space (Source (Source'First + First)) loop
         pragma Loop_Variant (Increases => First);
         pragma Loop_Invariant (First in Field.Offset .. Stop);
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Field.Offset .. First - 1 =>
                   Space (Source (Source'First + K))));
         First := First + 1;
      end loop;
      while Stop > First and then Space (Source (Source'First + (Stop - 1)))
      loop
         pragma Loop_Variant (Decreases => Stop);
         pragma Loop_Invariant (Stop in First .. Field.Offset + Field.Length);
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Stop .. Field.Offset + Field.Length - 1 =>
                   Space (Source (Source'First + K))));
         Stop := Stop - 1;
      end loop;
      return (First, Stop - First);
   end Trim;

   --  Once every byte is consumed or a syntax error has been found,
   --  the remaining model steps leave the result unchanged.
   procedure Settled (Source, Section, Key : String; Count : Natural)
   with
     Ghost => Static,
     Pre   =>
       Count <= Source'Length
       and then Done (Source, Model (Source, Section, Key, Count)),
     Post  =>
       Model (Source, Section, Key, Count)
       = Model (Source, Section, Key, Source'Length)
   is
      N : Natural := Count;
   begin
      while N < Source'Length loop
         pragma Loop_Variant (Increases => N);
         pragma Loop_Invariant (N <= Source'Length);
         pragma
           Loop_Invariant
             (Model (Source, Section, Key, N)
                = Model (Source, Section, Key, Count));
         N := N + 1;
      end loop;
   end Settled;

   function Lookup (Source, Section, Key : String) return Lookup_Result is
      S     : State := (0, Section'Length = 0, (Status => Missing));
      Count : Natural := 0
      with Ghost => Static;
   begin
      while not Done (Source, S) loop
         pragma Loop_Variant (Increases => S.Position);
         pragma
           Loop_Invariant
             (S.Position <= Source'Length and then Valid (Source, S.Item));
         pragma
           Loop_Invariant
             (Static =>
                Count <= S.Position
                and then S = Model (Source, Section, Key, Count));
         S := Step (Source, Section, Key, S);
         Count := Count + 1;
      end loop;
      Settled (Source, Section, Key, Count);
      return S.Item;
   end Lookup;
end Ini_Settings;
