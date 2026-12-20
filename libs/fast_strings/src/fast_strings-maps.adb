package body Fast_Strings.Maps
  with SPARK_Mode
is
   function Members (Bytes : String) return Byte_Set is
      Set : Byte_Set := [others => False];
   begin
      for I in Bytes'Range loop
         Set (Bytes (I)) := True;
         pragma
           Loop_Invariant
             (Static =>
                (for all C in Character =>
                   Set (C)
                   = (for some J in Bytes'First .. I => Bytes (J) = C)));
      end loop;
      return Set;
   end Members;

   function Find (S : String; Set : Byte_Set) return Natural is
   begin
      for I in S'Range loop
         if Set (S (I)) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (Static => (for all J in S'First .. I => not Set (S (J))));
      end loop;
      return 0;
   end Find;

   procedure Translate (S : in out String; Table : Mapping) is
   begin
      for I in S'Range loop
         S (I) := Table (S (I));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in S'First .. I =>
                   S (J) = Table (S'Loop_Entry (J))));
      end loop;
   end Translate;
end Fast_Strings.Maps;
