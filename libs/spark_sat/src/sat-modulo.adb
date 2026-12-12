package body SAT.Modulo
  with SPARK_Mode
is
   function Set
     (Trial : Assignment; Index : Positive; Value : Boolean) return Assignment
   is (Trial with delta Index => Value)
   with Pre => Index in Trial'Range;
   function Blank (N : Natural) return Assignment
   is ([1 .. N => False]);
   function Search
     (P        : Problem;
      Literals : Literal_Array;
      Ends     : End_Array;
      Trial    : Assignment;
      Left     : Natural) return Assignment
   with
     Pre                =>
       Trial'First = 1
       and then Trial'Last >= 0
       and then Valid (Trial'Last, Literals, Ends)
       and then Fits (P, Trial'Last)
       and then Left <= Trial'Last,
     Post               =>
       Search'Result'First = 1 and then Search'Result'Last = Trial'Last,
     Subprogram_Variant => (Decreases => Left);

   function Search
     (P        : Problem;
      Literals : Literal_Array;
      Ends     : End_Array;
      Trial    : Assignment;
      Left     : Natural) return Assignment
   is (if Left = 0
       then Trial
       else
         (declare
            First : constant Assignment :=
              Search (P, Literals, Ends, Set (Trial, Left, False), Left - 1);
          begin
            (if Solution (P, Literals, Ends, First)
             then First
             else
               Search
                 (P, Literals, Ends, Set (Trial, Left, True), Left - 1))));

   function Example
     (P         : Problem;
      Literals  : Literal_Array;
      Ends      : End_Array;
      Variables : Natural) return Assignment
   is (Search (P, Literals, Ends, Blank (Variables), Variables));

   procedure Completeness
     (P         : Problem;
      Literals  : Literal_Array;
      Ends      : End_Array;
      Candidate : Assignment)
   is
      procedure Follow (Trial : Assignment; Left : Natural)
      with
        Pre                =>
          Candidate'First = 1
          and then Candidate'Last >= 0
          and then Valid (Candidate'Last, Literals, Ends)
          and then Fits (P, Candidate'Last)
          and then Solution (P, Literals, Ends, Candidate)
          and then Trial'First = 1
          and then Trial'Last = Candidate'Last
          and then Left <= Trial'Last
          and then (for all I in Left + 1 .. Trial'Last =>
                      Trial (I) = Candidate (I)),
        Post               =>
          Solution
            (P, Literals, Ends, Search (P, Literals, Ends, Trial, Left)),
        Subprogram_Variant => (Decreases => Left);
      procedure Follow (Trial : Assignment; Left : Natural) is
      begin
         if Left = 0 then
            pragma Assert (Trial = Candidate);
            Preserve (P, Candidate, Trial);
         else
            if Candidate (Left) then
               Follow (Set (Trial, Left, True), Left - 1);
            else
               Follow (Set (Trial, Left, False), Left - 1);
            end if;
         end if;
      end Follow;
   begin
      Follow (Blank (Candidate'Last), Candidate'Last);
   end Completeness;

end SAT.Modulo;
