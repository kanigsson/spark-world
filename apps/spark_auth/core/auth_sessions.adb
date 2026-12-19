package body Auth_Sessions
  with SPARK_Mode
is
   function Find (T : Store; Key : Digest) return Index is
   begin
      for I in Slot loop
         if T (I).Used and then Same (T (I).Key, Key) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (for all J in Slot'First .. I =>
                not T (J).Used or T (J).Key /= Key);
      end loop;
      return 0;
   end Find;

   procedure Revoke (T : in out Store; Key : Digest) is
      I : constant Index := Find (T, Key);
   begin
      if I /= 0 then
         T (I) := (others => <>);
      end if;
   end Revoke;

   procedure Touch (T : in out Store; I : Slot; Now : Tick) is
   begin
      T (I).Seen := Now;
   end Touch;
end Auth_Sessions;
