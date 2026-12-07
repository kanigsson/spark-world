with Text_Lines;  use Text_Lines;
with Spark_Diffs; use Spark_Diffs;

--  Name complete byte lines on both sides in one collision-safe dictionary.
--  Names are the first occurrence in Old followed by New, not hash values.

package Line_Interning
  with SPARK_Mode, Always_Terminates
is
   Max_Bytes : constant := Natural'Last / 4;
   function Indexed (Text : String; Ends : Boundaries) return Boolean
   is (Text'First = 1
       and then Text'Length <= Max_Bytes
       and then Ends'First = 0
       and then Ends'Last in 0 .. Text'Length
       and then Ends (0) = 0
       and then Ends (Ends'Last) = Text'Length
       and then (for all I in 1 .. Ends'Last =>
                   Ends (I - 1) < Ends (I) and then Ends (I) <= Text'Length));

   function Normalize (Text : String) return String
   with
     Post =>
       Normalize'Result'First = 1
       and then Normalize'Result'Last = Text'Length
       and then Normalize'Result = Text;

   function Key
     (Old, New_Text : String; A, B : Boundaries; I : Positive) return String
   is (Normalize
         (if I <= A'Last
          then Old (A (I - 1) + 1 .. A (I))
          else New_Text (B (I - A'Last - 1) + 1 .. B (I - A'Last))))
   with
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Pre      =>
       Indexed (Old, A)
       and then Indexed (New_Text, B)
       and then I <= A'Last + B'Last,
     Post     =>
       Key'Result'First = 1 and then Key'Result'Last in 1 .. Max_Bytes;

   function Equivalent
     (Old, New_Text : String; A, B : Boundaries; Names : Sequence)
      return Boolean
   is (Names'First = 1
       and then Names'Last = A'Last + B'Last
       and then (for all I in Names'Range =>
                   Names (I) in 1 .. I
                   and then (for all J in Names'Range =>
                               (Names (I) = Names (J))
                               = (Key (Old, New_Text, A, B, I)
                                  = Key (Old, New_Text, A, B, J)))))
   with Ghost, Pre => Indexed (Old, A) and then Indexed (New_Text, B);

   procedure Intern
     (Old, New_Text : String;
      A, B          : Boundaries;
      Names         : out Sequence;
      Bucket_Limit  : Positive := 65_521)
   with
     Pre  =>
       Indexed (Old, A)
       and then Indexed (New_Text, B)
       and then Names'First = 1
       and then Names'Last = A'Last + B'Last,
     Post => Equivalent (Old, New_Text, A, B, Names);
end Line_Interning;
