private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
package BWT_Induced.Naming with SPARK_Mode is
   function Same_Block (Text : Symbols; P, Q, LP, LQ : Positive) return Boolean
   is (LP = LQ
       and then (for all J in 0 .. LP - 1 => Text (P + J) = Text (Q + J)))
   with
     Ghost,
     Pre      =>
       P in Text'Range
       and then Q in Text'Range
       and then LP <= Text'Last - P + 1
       and then LQ <= Text'Last - Q + 1,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Name_LMS
     (Text   : Symbols;
      SA     : Numbers;
      M      : Natural;
      Names  : in out Numbers;
      Labels : out Natural)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length <= BWT.Max_Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Names'First = 1
       and then Names'Length = Text'Length
       and then M <= Text'Length
       and then (for all I in 1 .. M =>
                   SA (I) in Text'Range and then Names (SA (I)) > 0)
       and then (for all I in 1 .. M =>
                   (for all J in 1 .. M => (if I /= J then SA (I) /= SA (J))))
       and then (for all P in Names'Range =>
                   Names (P) <= Text'Last - P + 1
                   and then (if Names (P) > 0
                             then (for some I in 1 .. M => SA (I) = P))),
     Post =>
       Labels <= M
       and then (Labels = 0) = (M = 0)
       and then (for all P in Names'Range =>
                   (Names (P) = 0) = (Names'Old (P) = 0)
                   and then Names (P) <= Labels)
       and then (if Labels = M
                 then (for all I in 1 .. M => Names (SA (I)) = I))
       and then (for all I in 2 .. M =>
                   (if Names (SA (I - 1)) /= Names (SA (I))
                    then
                      not Same_Block
                            (Text,
                             SA (I - 1),
                             SA (I),
                             Names'Old (SA (I - 1)),
                             Names'Old (SA (I)))))
       and then (for all I in 1 .. M =>
                   (for all J in I .. M =>
                      Names (SA (I)) <= Names (SA (J))
                      and then (if Names (SA (I)) = Names (SA (J))
                                then
                                  Same_Block
                                    (Text,
                                     SA (I),
                                     SA (J),
                                     Names'Old (SA (I)),
                                     Names'Old (SA (J))))));
   procedure Equal_At
     (Text               : Symbols;
      Lengths, Names, SA : Numbers;
      M                  : Natural;
      P, Q               : Positive)
   with
     Ghost,
     Pre  =>
       Text'First = 1
       and then Text'Length <= BWT.Max_Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then M <= SA'Length
       and then Lengths'First = 1
       and then Names'First = 1
       and then Lengths'Length = Text'Length
       and then Names'Length = Text'Length
       and then P in Text'Range
       and then Q in Text'Range
       and then Names (P) > 0
       and then Names (P) = Names (Q)
       and then (for all S in Text'Range =>
                   (if Names (S) > 0
                    then
                      Lengths (S) in 1 .. Text'Last - S + 1
                      and then (for some I in 1 .. M => SA (I) = S)))
       and then (for all I in 1 .. M =>
                   SA (I) in Text'Range and then Names (SA (I)) > 0)
       and then (for all I in 1 .. M =>
                   (for all J in I .. M =>
                      (if Names (SA (I)) = Names (SA (J))
                       then
                         Same_Block
                           (Text,
                            SA (I),
                            SA (J),
                            Lengths (SA (I)),
                            Lengths (SA (J)))))),
     Post =>
       Lengths (P) = Lengths (Q)
       and then (for all J in 0 .. Lengths (P) - 1 =>
                   Text (P + J) = Text (Q + J));
end BWT_Induced.Naming;
