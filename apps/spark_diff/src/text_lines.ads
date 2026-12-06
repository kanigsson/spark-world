--  Byte positions are counts of consumed bytes. LF belongs to its line.

package Text_Lines
  with SPARK_Mode, Pure, Always_Terminates
is
   function Next_End (Text : String; Before : Natural) return Natural
   with
     Pre  =>
       Text'First >= 1
       and then Before >= Text'First - 1
       and then Before < Text'Last,
     Post =>
       Next_End'Result in Before + 1 .. Text'Last
       and then (Next_End'Result = Text'Last
                 or else Text (Next_End'Result) = ASCII.LF)
       and then (for all I in Before + 1 .. Next_End'Result - 1 =>
                   Text (I) /= ASCII.LF);

   function Remaining (Text : String; Before : Natural) return Natural
   is (if Before >= Text'Last
       then 0
       else 1 + Remaining (Text, Next_End (Text, Before)))
   with
     Ghost,
     Pre                =>
       Text'First >= 1
       and then Before in Text'First - 1 .. Text'First - 1 + Text'Length,
     Post               =>
       Remaining'Result <= Text'First - 1 + Text'Length - Before,
     Subprogram_Variant => (Increases => Before);

   function Line_Count (Text : String) return Natural
   with
     Pre  => Text'First >= 1,
     Post =>
       Line_Count'Result = Remaining (Text, Text'First - 1)
       and then Line_Count'Result <= Text'Length;

   type Boundaries is array (Natural range <>) of Natural;
   function Frames (Text : String; Ends : Boundaries) return Boolean
   is (Text'First >= 1
       and then Ends'First = 0
       and then Ends'Length > 0
       and then Ends (0) = Text'First - 1
       and then Ends (Ends'Last) = Text'First - 1 + Text'Length
       and then (for all I in 1 .. Ends'Last =>
                   Ends (I - 1) < Text'Last
                   and then Ends (I - 1) >= Text'First - 1
                   and then Ends (I) = Next_End (Text, Ends (I - 1))));

   procedure Split (Text : String; Ends : out Boundaries)
   with
     Pre  =>
       Text'First >= 1
       and then Ends'First = 0
       and then Ends'Last = Line_Count (Text),
     Post =>
       Frames (Text, Ends)
       and then (for all I in 1 .. Ends'Last =>
                   I <= Ends (I)
                   and then Ends (I - 1) < Ends (I)
                   and then Ends (I) <= Text'Last
                   and then (I = Ends'Last
                             or else Text (Ends (I)) = ASCII.LF));
end Text_Lines;
