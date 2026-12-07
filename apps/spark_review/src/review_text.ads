--  Byte-transparent terminal text: controls become visible ASCII escapes.

package Review_Text
  with SPARK_Mode, Always_Terminates
is
   Max_Input  : constant := 16 * 1024 * 1024;
   function Width (C : Character) return Positive
   is (if (C < ' ' and then C /= ASCII.HT) or else C = ASCII.DEL
       then 4
       else 1);
   Hex_Digits : constant String := "0123456789abcdef";
   function Hex (N : Natural) return Character
   is (Hex_Digits (N + 1))
   with Pre => N <= 15;
   function Piece (C : Character) return String
   is (if Width (C) = 1
       then (1 => C)
       else
         "\x" & Hex (Character'Pos (C) / 16) & Hex (Character'Pos (C) mod 16))
   with
     Post => Piece'Result'First = 1 and then Piece'Result'Length = Width (C);

   function Model (Text : String; N : Natural) return String
   is (if N = 0 then "" else Model (Text, N - 1) & Piece (Text (N)))
   with
     Ghost,
     Pre                =>
       Text'First = 1
       and then Text'Length <= Max_Input
       and then N <= Text'Length,
     Post               =>
       Model'Result'First = 1 and then Model'Result'Length <= 4 * N,
     Subprogram_Variant => (Decreases => N);

   procedure Escape (Text : String; Output : out String; Last : out Natural)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length <= Max_Input
       and then Output'First = 1
       and then Output'Last = Output'Length
       and then Output'Length in 4 * Text'Length .. 4 * Max_Input,
     Post =>
       Last <= Output'Length
       and then Last <= 4 * Text'Length
       and then Output (1 .. Last) = Model (Text, Text'Length);
   function Body_Length (Raw : String) return Natural
   is (Raw'Length
       - (if Raw'Length > 0 and then Raw (Raw'Last) = ASCII.LF then 1 else 0));
   procedure Line_Image
     (Raw        : String;
      Prefix     : Character;
      Output     : out String;
      Last       : out Natural;
      Missing_LF : out Boolean)
   with
     Pre  =>
       Raw'First = 1
       and then Raw'Last = Raw'Length
       and then Raw'Length in 1 .. Max_Input
       and then Prefix in ' ' | '+' | '-'
       and then Output'First = 1
       and then Output'Last = Output'Length
       and then Output'Length in 1 + 4 * Raw'Length .. 1 + 4 * Max_Input,
     Post =>
       Last <= Output'Length
       and then Last <= 1 + 4 * Raw'Length
       and then Missing_LF = (Raw (Raw'Last) /= ASCII.LF)
       and then Output (1 .. Last) = Prefix & Model (Raw, Body_Length (Raw));
end Review_Text;
