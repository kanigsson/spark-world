package Prefixes
  with SPARK_Mode, Pure, Always_Terminates
is
   function Rank (S : String; N : Natural) return Natural
   is (if N = 0 then 0 else Rank (S, N - 1) + Boolean'Pos (S (N) = '1'))
   with
     Ghost,
     Pre                => S'First = 1 and N <= S'Length,
     Post               => Rank'Result <= N,
     Subprogram_Variant => (Decreases => N);

   function Resume (S : String; Done, Saved : Natural) return Natural
   with
     Pre  =>
       S'First = 1 and then Done <= S'Length and then Saved = Rank (S, Done),
     Post => Resume'Result = Rank (S, S'Length);

   type Samples is array (Positive range <>) of Natural;
   function Peak (S : Samples; N : Natural) return Natural
   is (if N = 0 then 0 else Natural'Max (Peak (S, N - 1), S (N)))
   with
     Ghost,
     Pre                => S'First = 1 and N <= S'Length,
     Subprogram_Variant => (Decreases => N);

   function Maximum (S : Samples) return Natural
   with Pre => S'First = 1, Post => Maximum'Result = Peak (S, S'Length);
end Prefixes;
