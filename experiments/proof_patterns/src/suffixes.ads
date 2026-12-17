package Suffixes
  with SPARK_Mode, Pure, Always_Terminates
is
   function Hits (S : String; From : Positive; X : Character) return Natural
   is (if From > S'Last
       then 0
       else Boolean'Pos (S (From) = X) + Hits (S, From + 1, X))
   with
     Ghost,
     Pre                =>
       S'Last < Positive'Last and S'First <= From and From - 1 <= S'Last,
     Post               => Hits'Result <= S'Last - From + 1,
     Subprogram_Variant => (Increases => From);

   function Count (S : String; From : Positive; X : Character) return Natural
   with
     Pre  => S'Last < Positive'Last and S'First <= From and From - 1 <= S'Last,
     Post => Count'Result = Hits (S, From, X);

   function Is_First
     (S : String; From : Positive; X : Character; Position : Natural)
      return Boolean
   is (if Position = 0
       then (for all K in From .. S'Last => S (K) /= X)
       else
         Position in From .. S'Last
         and then S (Position) = X
         and then (for all K in From .. Position - 1 => S (K) /= X))
   with Ghost, Pre => S'First <= From;

   function Find (S : String; From : Positive; X : Character) return Natural
   with
     Pre  => S'First <= From and From - 1 <= S'Last,
     Post => Is_First (S, From, X, Find'Result);
end Suffixes;
