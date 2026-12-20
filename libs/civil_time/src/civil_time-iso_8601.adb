with Ore.Characters; use Ore.Characters;

package body Civil_Time.ISO_8601
  with SPARK_Mode
is
   subtype Pair is String (1 .. 2);
   subtype Field is Integer range -1 .. 99;
   function Read_Pair (A, B : Character) return Field
   is (if Is_Digit (A) and then Is_Digit (B)
       then 10 * Value (A) + Value (B)
       else -1);

   function Two (N : Natural) return Pair
   is ([Symbol (N / 10), Symbol (N mod 10)])
   with
     Pre  => N <= 99,
     Post => (Static => Read_Pair (Two'Result (1), Two'Result (2)) = N);

   function Parse_Date (Text : String) return Date_Result
   is (if Text'Length /= 10
       then (Valid => False)
       else
         (declare
            S : constant Date_Text := Text;
            C : constant Field := Read_Pair (S (1), S (2));
            Y : constant Field := Read_Pair (S (3), S (4));
            M : constant Field := Read_Pair (S (6), S (7));
            D : constant Field := Read_Pair (S (9), S (10));
          begin
            (if S (5) = '-'
               and then S (8) = '-'
               and then C >= 0
               and then Y >= 0
               and then Valid_Date (100 * C + Y, M, D)
             then (True, (100 * C + Y, M, D))
             else (Valid => False))));

   function Image (D : Date) return Date_Text is
   begin
      return
        Two (D.Year / 100)
        & Two (D.Year mod 100)
        & '-'
        & Two (D.Month)
        & '-'
        & Two (D.Day);
   end Image;

   function Parse_Time (Text : String) return Time_Result
   is (if Text'Length /= 12
       then (Valid => False)
       else
         (declare
            S   : constant Time_Text := Text;
            H   : constant Field := Read_Pair (S (1), S (2));
            M   : constant Field := Read_Pair (S (4), S (5));
            Sec : constant Field := Read_Pair (S (7), S (8));
            F   : constant Field := Read_Pair (S (10), S (11));
            U   : constant Code := Value (S (12));
          begin
            (if S (3) = ':'
               and then S (6) = ':'
               and then S (9) = '.'
               and then F >= 0
               and then U >= 0
               and then Valid_Time (H, M, Sec, 10 * F + U)
             then (True, (H, M, Sec, 10 * F + U))
             else (Valid => False))));

   function Image (T : Time_Of_Day) return Time_Text is
   begin
      return
        Two (T.Hour)
        & ':'
        & Two (T.Minute)
        & ':'
        & Two (T.Second)
        & '.'
        & Two (T.Millisecond / 10)
        & Symbol (T.Millisecond mod 10);
   end Image;

   subtype Zone_Text is String (1 .. 6);
   function Parse_Offset (Text : String) return Offset_Result
   is (if Text = "Z"
       then (True, (True, 0))
       elsif Text'Length /= 6
       then (Valid => False)
       else
         (declare
            S : constant Zone_Text := Text;
            H : constant Field := Read_Pair (S (2), S (3));
            M : constant Field := Read_Pair (S (5), S (6));
            N : constant Integer := H * 60 + M;
          begin
            (if S (1) not in '+' | '-'
               or else S (4) /= ':'
               or else H not in Hour_Number
               or else M not in Minute_Number
             then (Valid => False)
             elsif S (1) = '+'
             then (True, (True, N))
             elsif N = 0
             then (True, (Known => False))
             else (True, (True, -N)))));

   function Image (O : UTC_Offset) return String is
   begin
      if not O.Known then
         return "-00:00";
      elsif O.Minutes = 0 then
         return "Z";
      else
         return
           (if O.Minutes < 0 then '-' else '+')
           & Two (abs O.Minutes / 60)
           & ':'
           & Two (abs O.Minutes mod 60);
      end if;
   end Image;

   function Image (X : Timestamp) return String is
   begin
      return
        Image (X.Local.Day) & 'T' & Image (X.Local.Time) & Image (X.Offset);
   end Image;
end Civil_Time.ISO_8601;
