package body BWT_Induced.Suffixes.Fast.Queue_State
  with SPARK_Mode
is
   procedure Advance
     (A                    : S.Insertions;
      Words, Before, After : Slots;
      Offset               : Natural;
      Forward, Preplaced   : Boolean;
      T, Local             : Natural;
      At_Row               : Positive;
      Word                 : Integer) is
   begin
      for R in A'Range loop
         if Visible (A (R), Forward, Preplaced, S.Next_Time (T, Forward)) then
            pragma
              Assert
                (R = Local or else Visible (A (R), Forward, Preplaced, T));
            pragma
              Assert
                (After (Offset + R)'Initialized
                   and then After (Offset + R) = Words (R));
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (if Visible
                      (A (J), Forward, Preplaced, S.Next_Time (T, Forward))
                 then
                   After (Offset + J)'Initialized
                   and then After (Offset + J) = Words (J)));
      end loop;
   end Advance;
end BWT_Induced.Suffixes.Fast.Queue_State;
