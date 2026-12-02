package body BWT_Induced.Suffixes.Fast.Schedule
  with SPARK_Mode
is
   procedure Destination (A : Insertions; R : Positive; Lo, Hi : Natural) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", In_Order);
      C : constant Positive := A (R).Letter;
      F : constant Boolean := A (R).Forward;
      T : constant Natural := A (R).Source;
   begin
      for I in A'Range loop
         if F then
            pragma Assert (Seen (A (I), C, F, T) = (I in Lo + 1 .. R - 1));
         else
            pragma Assert (Seen (A (I), C, F, T) = (I in R + 1 .. Hi));
         end if;
         pragma
           Loop_Invariant
             (Count (A, C, F, T, I)
                = (if F
                   then Integer'Max (0, Integer'Min (I, R - 1) - Lo)
                   else Integer'Max (0, Integer'Min (I, Hi) - R)));
      end loop;
   end Destination;

   procedure Tick
     (A : Insertions; Forward : Boolean; Time, R : Natural; C : Positive)
   is
      Next : constant Natural := Next_Time (Time, Forward);
   begin
      for I in A'Range loop
         pragma
           Assert
             ((Seen (A (I), C, Forward, Next)
               and then not Seen (A (I), C, Forward, Time))
                = (I = R and then A (I).Letter = C));
         pragma
           Loop_Invariant
             (Count (A, C, Forward, Next, I)
                = Count (A, C, Forward, Time, I)
                  + Boolean'Pos (R in 1 .. I and then A (R).Letter = C));
      end loop;
   end Tick;
end BWT_Induced.Suffixes.Fast.Schedule;
