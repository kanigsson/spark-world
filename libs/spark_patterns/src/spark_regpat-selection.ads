with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;

private package Spark_Regpat.Selection
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  The API uses inclusive Ada indices. A start beyond Positive'Last
   --  has no representation, even for a zero-length match.
   function Last_Start (Data : String; W : Span) return Natural
   is (Natural'Min (W.Hi, Natural'Last - Origin (Data)))
   with Inline;

   function Location (Data : String; R : Span) return Match_Location
   is (if R.Lo > R.Hi
         or else R.Lo > Natural'Last - Origin (Data)
         or else R.Hi > Data'Length
       then No_Match
       else (Origin (Data) + R.Lo, (Origin (Data) - 1) + R.Hi))
   with Inline;

   function Project
     (Data : String; Base : Natural; A : Verdict) return Model.All_Matches
   is ([for I in Match_Count =>
          (if not A.Found
           then No_Match
           elsif I = 0
           then Location (Data, (Base, A.Last))
           else Location (Data, A.Captures (I)))])
   with Ghost => Static;

   function Try_From
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural)
      return Model.All_Matches
   is (if Base > Last_Start (Data, W)
       then [others => No_Match]
       else
         (declare
            A : constant Verdict := Solve (P, Data, W, Initial (P, Base));
          begin
            (if A.Found
             then Project (Data, Base, A)
             else Try_From (P, Data, W, Base + 1))))
   with
     Ghost              => Static,
     Pre                => W.Hi <= Data'Length and Base >= W.Lo,
     Subprogram_Variant => (Increases => Base);

   function Answer
     (P          : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive) return Model.All_Matches
   is (declare
         W : constant Span := Window (Data, Data_First, Data_Last);
       begin
         (if Enabled (P)
          then Try_From (P, Data, W, W.Lo)
          else [others => No_Match]))
   with Ghost => Static;

   function At_Index
     (P          : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive;
      Index      : Positive) return Model.All_Matches
   with Ghost => Static;
   procedure Prove
     (P          : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive)
   with
     Ghost => Static,
     Post  =>
       (declare
          M : constant Model.All_Matches :=
            Answer (P, Data, Data_First, Data_Last);
        begin
          Model.Consistent (M, P.Count, Data, Data_First, Data_Last)
          and then (if Model.Found (M)
                    then
                      At_Index (P, Data, Data_First, Data_Last, M (0).First)
                      = M)
          and then (for all I in Positive =>
                      (if not Model.Found (M) or else I < M (0).First
                       then
                         not Model.Found
                               (At_Index
                                  (P, Data, Data_First, Data_Last, I)))));
end Spark_Regpat.Selection;
