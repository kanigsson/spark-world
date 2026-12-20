package body Ore.Records
  with SPARK_Mode
is
   --  Prove the prefix property without rescanning every prefix at run time.
   --  The executable postcondition checks the final span in linear time.
   pragma Assertion_Policy (Loop_Invariant => Ignore);

   function Scan (Data : String; Delimiter : Character) return Fragment is
   begin
      for I in Data'Range loop
         if Data (I) = Delimiter then
            return (I - Data'First, True);
         end if;
         pragma
           Loop_Invariant
             (for all J in Data'First .. I => Data (J) /= Delimiter);
      end loop;
      return (Data'Length, False);
   end Scan;
end Ore.Records;
