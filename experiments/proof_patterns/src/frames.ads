package Frames
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure Fill (S : in out String; First, Last : Positive; C : Character)
   with
     Pre  => First in S'Range and Last in S'Range,
     Post =>
       (for all J in S'Range =>
          S (J) = (if J in First .. Last then C else S'Old (J)));

   -- Replace the digits, leaving all other characters intact.
   procedure Redact (S : in out String)
   with
     Post =>
       (for all J in S'Range =>
          S (J) = (if S'Old (J) in '0' .. '9' then '*' else S'Old (J)));
end Frames;
