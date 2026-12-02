package body BWT_Induced.Suffixes.Fast.Stamps
  with SPARK_Mode
is
   procedure Ticked
     (A : S.Insertions; Forward : Boolean; Time, R : Natural; C : Positive)
   is
      Next : constant Natural := S.Next_Time (Time, Forward);
   begin
      for J in A'Range loop
         pragma
           Assert
             ((S.Seen (A (J), C, Forward, Next)
               and then not S.Seen (A (J), C, Forward, Time))
                = (J = R and then A (J).Letter = C));
         pragma
           Loop_Invariant
             (Prior (A, C, Forward, Next, J)
                = (if R in 1 .. J and then A (R).Letter = C
                   then Time
                   else Prior (A, C, Forward, Time, J)));
      end loop;
   end Ticked;

   procedure At_Neighbor (A : S.Insertions; R : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", S.In_Order);
      C : constant Positive := A (R).Letter;
      F : constant Boolean := A (R).Forward;
      T : constant Natural := A (R).Source;
      K : constant Natural := Neighbor (A, R);
   begin
      for J in A'Range loop
         if S.Seen (A (J), C, F, T) then
            if F then
               pragma Assert (J < R);
               pragma
                 Assert
                   (A (J).Letter <= A (R - 1).Letter
                      and then A (R - 1).Letter <= C);
               pragma Assert (K = R - 1 and then A (J).Source <= A (K).Source);
            else
               pragma Assert (J > R);
               pragma
                 Assert
                   (A (R + 1).Letter <= A (J).Letter
                      and then C <= A (R + 1).Letter);
               pragma Assert (K = R + 1 and then A (J).Source >= A (K).Source);
            end if;
         end if;
         if K = 0 then
            pragma Assert (not S.Seen (A (J), C, F, T));
         elsif J = K then
            pragma Assert (S.Seen (A (J), C, F, T));
         end if;
         pragma
           Loop_Invariant
             (if K = 0
                then Prior (A, C, F, T, J) = 0
                elsif J >= K
                then Prior (A, C, F, T, J) = A (K).Source
                elsif F
                then Prior (A, C, F, T, J) <= A (K).Source
                else
                  Prior (A, C, F, T, J) = 0
                  or else Prior (A, C, F, T, J) >= A (K).Source);
      end loop;
   end At_Neighbor;
end BWT_Induced.Suffixes.Fast.Stamps;
