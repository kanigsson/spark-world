package body Frames
  with SPARK_Mode
is
   procedure Write (S : in out String; I : Positive; C : Character)
   with
     Pre  => I in S'Range,
     Post =>
       S (I) = C
       and then (for all J in S'Range => (if J /= I then S (J) = S'Old (J)))
   is
   begin
      S (I) := C;
   end Write;

   procedure Fill (S : in out String; First, Last : Positive; C : Character) is
   begin
      for I in First .. Last loop
         Write (S, I, C);
         pragma Loop_Invariant (for all J in First .. I => S (J) = C);
         pragma
           Loop_Invariant
             (for all J in S'Range =>
                (if J not in First .. I then S (J) = S'Loop_Entry (J)));
      end loop;
   end Fill;

   procedure Redact (S : in out String) is
   begin
      for I in S'Range loop
         if S (I) in '0' .. '9' then
            Write (S, I, '*');
         end if;
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) in '0' .. '9'
                   then '*'
                   else S'Loop_Entry (J)));
         pragma
           Loop_Invariant
             (for all J in S'Range =>
                (if J > I then S (J) = S'Loop_Entry (J)));
      end loop;
   end Redact;
end Frames;
