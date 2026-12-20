package body Ore.Decimals
  with SPARK_Mode
is
   function Read
     (Text : String; Limit : Natural := Natural'Last) return Read_Result
   is
      N : Accumulator := 0;
   begin
      if Text'Length = 0 then
         return (Empty, 0);
      end if;
      for I in Text'Range loop
         pragma
           Loop_Invariant
             (Static =>
                N >= 0
                and then N = Prefix (Text (Text'First .. I - 1), Limit));
         N := Append_Digit (N, Text (I), Limit);
         if N < 0 then
            if Text (I) in '0' .. '9' then
               return (Too_Large, I - Text'First);
            else
               return (Non_Digit, I - Text'First);
            end if;
         end if;
      end loop;
      return (Ok, N);
   end Read;
end Ore.Decimals;
