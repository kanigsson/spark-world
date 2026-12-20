package body Command_Options
  with SPARK_Mode
is
   function T (Value : String) return Text is
      Result : Text;
   begin
      Result.Data (1 .. Value'Length) := Value;
      Result.Length := Value'Length;
      return Result;
   end T;

   function Find (Options : Option_Array; Argument : String) return Natural is
   begin
      for J in Options'Range loop
         if Matches (Options (J), Argument) then
            return J;
         end if;
         pragma
           Loop_Invariant
             (for all I in Options'First .. J =>
                not Matches (Options (I), Argument));
      end loop;
      return 0;
   end Find;

   function Step
     (Options       : Option_Array;
      Argument      : String;
      Before        : Cursor;
      Total         : Positive;
      Unknown_Short : Unknown_Short_Policy := Reject) return Decision
   is
      D : Decision := (Operand, 0, Before);
   begin
      D.After.Consumed := Before.Consumed + 1;
      if not Before.End_Options
        and then Argument'Length > 1
        and then Argument (Argument'First) = '-'
      then
         if Argument = "--" then
            D.Kind := Separator;
            D.After.End_Options := True;
         else
            D.Index := Find (Options, Argument);
            if D.Index /= 0 then
               D.Kind := Switch;
               if Options (D.Index).Value_Name.Length /= 0 then
                  if D.After.Consumed = Total then
                     D.Kind := Missing_Value;
                  else
                     D.After.Consumed := D.After.Consumed + 1;
                  end if;
               end if;
            elsif Unknown_Short = Reject
              or else Argument (Argument'First + 1) = '-'
            then
               D.Kind := Unknown;
            end if;
         end if;
      end if;
      if D.Kind = Operand then
         D.After.Operands := Before.Operands + 1;
      end if;
      return D;
   end Step;
end Command_Options;
