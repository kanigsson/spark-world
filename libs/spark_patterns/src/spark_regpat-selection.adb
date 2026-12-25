with Spark_Regpat.Spans;

package body Spark_Regpat.Selection
  with SPARK_Mode
is
   function At_Offset
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural)
      return Model.All_Matches
   is (if Base not in W.Lo .. Last_Start (Data, W)
       then [others => No_Match]
       else Project (Data, Base, Solve (P, Data, W, Initial (P, Base))))
   with Ghost => Static, Pre => W.Hi <= Data'Length;

   function At_Index
     (P          : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive;
      Index      : Positive) return Model.All_Matches
   is (if not Enabled (P) or else Index < Origin (Data)
       then [others => No_Match]
       else
         At_Offset
           (P,
            Data,
            Window (Data, Data_First, Data_Last),
            Index - Origin (Data)));

   function Fits
     (M           : Model.All_Matches;
      Data        : String;
      Base, Limit : Natural;
      Count       : Match_Count) return Boolean
   is (if not Model.Found (M)
       then (for all C of M => C = No_Match)
       else
         M (0).First >= Origin (Data)
         and then M (0).First - Origin (Data) >= Base
         and then M (0).Last >= M (0).First - 1
         and then M (0).Last - (Origin (Data) - 1) <= Limit
         and then Model.Contains_Groups (M, Count))
   with Ghost => Static;

   procedure Project_Success
     (Data  : String;
      W     : Span;
      Base  : Natural;
      A     : Verdict;
      Count : Match_Count)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Base)
       and then Base <= Last_Start (Data, W)
       and then A.Found
       and then Spans.Contained (A, Base, W.Hi, Count),
     Post  =>
       Fits (Project (Data, Base, A), Data, Base, W.Hi, Count)
       and then Project (Data, Base, A) (0).First = Origin (Data) + Base
   is
      M : constant Model.All_Matches := Project (Data, Base, A);
   begin
      pragma
        Assert (M (0) = (Origin (Data) + Base, Origin (Data) - 1 + A.Last));
      for I in 1 .. Max_Paren_Count loop
         pragma Assert (M (I) = Location (Data, A.Captures (I)));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                M (J) = No_Match
                or else (J <= Count
                         and then M (J).First >= M (0).First
                         and then M (J).Last
                                  in M (J).First - 1 .. M (0).Last));
      end loop;
   end Project_Success;

   procedure Earliest
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural)
   with
     Ghost              => Static,
     Pre                => W.Hi <= Data'Length and then Base >= W.Lo,
     Post               =>
       (declare
          M : constant Model.All_Matches := Try_From (P, Data, W, Base);
        begin
          Fits (M, Data, Base, W.Hi, P.Count)
          and then (if Model.Found (M)
                    then
                      At_Offset (P, Data, W, M (0).First - Origin (Data)) = M)
          and then (for all K in Base .. Last_Start (Data, W) =>
                      (if not Model.Found (M)
                         or else K < M (0).First - Origin (Data)
                       then not Model.Found (At_Offset (P, Data, W, K))))),
     Subprogram_Variant => (Increases => Base)
   is
   begin
      if Base <= Last_Start (Data, W) then
         declare
            A : constant Verdict := Solve (P, Data, W, Initial (P, Base));
         begin
            if A.Found then
               Spans.Trial (P, Data, W, Base);
               Project_Success (Data, W, Base, A, P.Count);
            else
               pragma Assert (not Model.Found (At_Offset (P, Data, W, Base)));
               Earliest (P, Data, W, Base + 1);
            end if;
         end;
      end if;
   end Earliest;

   procedure Prove
     (P          : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive)
   is
      W : constant Span := Window (Data, Data_First, Data_Last);
      M : constant Model.All_Matches :=
        Answer (P, Data, Data_First, Data_Last);
   begin
      if Enabled (P) then
         Earliest (P, Data, W, W.Lo);
         pragma Assert (Fits (M, Data, W.Lo, W.Hi, P.Count));
         if Model.Found (M) then
            pragma Assert (W.Lo <= W.Hi);
            pragma Assert (M (0).First >= Data_First);
            pragma Assert (M (0).Last <= Data_Last);
         end if;
      end if;
   end Prove;
end Spark_Regpat.Selection;
