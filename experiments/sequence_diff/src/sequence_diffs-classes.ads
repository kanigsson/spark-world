with Diff_Increasing;

generic
   with function Hash (Value : Symbol) return Natural is <>;
package Sequence_Diffs.Classes with SPARK_Mode, Pure is
   subtype Numbers is Diff_Increasing.Numbers;
   function Equivalent (Text : Sequence; Id : Numbers) return Boolean
   is (Text'First = 1
       and then Id'First = 1
       and then Text'Last = Id'Last
       and then (for all I in Text'Range =>
                   Id (I) in 1 .. I
                   and then (for all J in Text'Range =>
                               (Id (I) = Id (J)) = (Text (I) = Text (J)))));
   procedure Classify (Text : Sequence; Id : out Numbers)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Text'First = 1
       and then Text'Last in 0 .. 2 * Max_Length
       and then Id'First = 1
       and then Id'Last = Text'Last,
     Post   => Equivalent (Text, Id);
end Sequence_Diffs.Classes;
