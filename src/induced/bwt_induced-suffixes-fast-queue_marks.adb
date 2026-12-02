package body BWT_Induced.Suffixes.Fast.Queue_Marks
  with SPARK_Mode
is
   procedure At_Write
     (Text       : Numbers;
      First      : Positive;
      Phase      : D.Phase;
      Rows, Feed : Positions;
      A          : S.Insertions;
      Forward    : Boolean;
      T          : Natural)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", S.In_Order);
      P : constant Positive := Q.Emit (Text, First, Feed, Forward, T);
      R : constant Natural := D.Row (Text, First, P, Phase);
   begin
      Q.Produced (Text, First, Feed, Forward, T);
      pragma Assert (R in Rows'Range and then Rows (R) = P);
      pragma
        Assert
          (A (R).Letter = Text (P)
             and then A (R).Source = T
             and then A (R).Forward = Forward);
      Fast.Stamps.At_Neighbor (A, R);
      declare
         K : constant Natural := Fast.Stamps.Neighbor (A, R);
      begin
         if K = 0 then
            if Forward and then R > 1 then
               pragma
                 Assert
                   (Text (Rows (R - 1)) /= Text (P)
                      or else F.L_Type (Text, Rows (R - 1))
                              /= F.L_Type (Text, P));
            elsif not Forward and then R < Rows'Last then
               pragma
                 Assert
                   (Text (Rows (R + 1)) /= Text (P)
                      or else F.L_Type (Text, Rows (R + 1))
                              /= F.L_Type (Text, P));
            end if;
            pragma
              Assert
                ((if Forward
                  then FC.Start (Text, Rows, Phase, R)
                  else FC.Last (Text, Rows, Phase, R)));
         else
            declare
               Other : constant Positive := Rows (K);
               U     : constant Natural := A (K).Source;
            begin
               pragma
                 Assert
                   (A (K).Forward = Forward and then Text (Other) = Text (P));
               pragma Assert ((if Forward then U < T else T < U));
               D.Direction (Text, First, Other, Phase);
               if Other < Text'Last then
                  pragma
                    Assert
                      (I.Eligible
                         (Text, First, Other + 1, Q.Stream_For (Forward)));
                  pragma
                    Assert (U in Feed'Range and then Feed (U) = Other + 1);
               end if;
               if U = 0 then
                  pragma
                    Assert
                      (Forward
                         and then Other = Text'Last
                         and then P < Text'Last);
                  pragma
                    Assert
                      (O.Fragment (Text, Other + 1, P + 1, True) = O.Less);
                  pragma
                    Assert (I.Key_Order (Text, Other, P, Phase) /= O.Equal);
               else
                  pragma Assert (T in Feed'Range and then Feed (T) = P + 1);
                  if Forward then
                     FC.Between (Text, First, Feed, I.Forward, True, U, T);
                     I.Prepend (Text, Other, P, Phase);
                  else
                     FC.Between (Text, First, Feed, I.Backward, False, T, U);
                     I.Prepend (Text, P, Other, Phase);
                  end if;
               end if;
               pragma
                 Assert
                   ((if Forward
                     then FC.Start (Text, Rows, Phase, R)
                     else FC.Last (Text, Rows, Phase, R))
                      = (Label (Text, Feed, Forward, T)
                         /= Label (Text, Feed, Forward, U)));
            end;
         end if;
      end;
   end At_Write;
end BWT_Induced.Suffixes.Fast.Queue_Marks;
