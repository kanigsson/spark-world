--  The compiler and all three matching interfaces agree as observed by
--  a SPARK client with no access to the private representation.
with Spark_Regpat; use Spark_Regpat;

procedure Verify_Regpat
  (Expression, Data : String;
   Size             : Program_Size;
   Data_First       : Integer;
   Data_Last        : Positive)
with
  SPARK_Mode,
  Always_Terminates,
  Global            => null,
  Pre               => Size > 0,
  Exceptional_Cases =>
    (Expression_Error => not Model.Legal (Expression, No_Flags),
     Storage_Error    =>
       Model.Legal (Expression, No_Flags)
       and then Size < Model.Needed (Expression, No_Flags))
is
   P     : Pattern_Matcher (Size);
   Used  : Program_Size;
   M, N  : Match_Array (0 .. Max_Paren_Count);
   Pos   : Natural;
   Found : Boolean;
begin
   Compile (P, Expression);
   pragma
     Assert (Static => Paren_Count (P) = Model.Groups (Expression, No_Flags));
   Match (P, Data, M, Data_First, Data_Last);
   pragma
     Assert
       (Static =>
          Match (P, Data, Data_First, Data_Last) = (M (0) /= No_Match));
   pragma
     Assert
       (Static =>
          Match (P, Data, Data_First, Data_Last) = Model.Position (M, Data));
   Model.Lemma_Selection (P, Data, Data_First, Data_Last);
   Model.Lemma_Search (P, Expression, Data, No_Flags, Data_First, Data_Last);
   if M (0) = No_Match then
      pragma Assert (Static => (for all C of M => C = No_Match));
      pragma
        Assert
          (Static =>
             (for all I in Positive =>
                not Model.Found
                      (Model.At_Index (P, Data, Data_First, Data_Last, I))));
   else
      pragma
        Assert (Static => M (0).First > 0 and then M (0).Last <= Data_Last);
      pragma
        Assert
          (Static =>
             M = Model.At_Index (P, Data, Data_First, Data_Last, M (0).First));
      pragma
        Assert
          (Static =>
             (for all I in 1 .. M (0).First - 1 =>
                not Model.Found
                      (Model.At_Index (P, Data, Data_First, Data_Last, I))));
      pragma
        Assert
          (Static =>
             (for all I in M'Range =>
                (if M (I) /= No_Match
                 then
                   M (I).First >= M (0).First
                   and then M (I).Last <= M (0).Last
                   and then M (I).Last >= M (I).First - 1)));
   end if;
   Match (Expression, Data, N, Size, Data_First, Data_Last);
   pragma Assert (Static => M = N);
   Pos := Match (Expression, Data, Size, Data_First, Data_Last);
   Found := Match (Expression, Data, Size, Data_First, Data_Last);
   pragma Assert (Static => Found = (M (0) /= No_Match));
   pragma Assert (Static => Pos = Model.Position (M, Data));
   Match (Expression, Data, N, Auto_Size, Data_First, Data_Last);
   pragma Assert (Static => M = N);

   --  Reusing storage cannot accumulate captures from the previous
   --  compilation or change the interpretation of backreferences.
   Compile (P, Expression, Used);
   pragma Assert (Static => Used = Model.Needed (Expression, No_Flags));
   pragma
     Assert (Static => Paren_Count (P) = Model.Groups (Expression, No_Flags));
   Match (P, Data, N, Data_First, Data_Last);
   pragma Assert (Static => M = N);
end Verify_Regpat;
