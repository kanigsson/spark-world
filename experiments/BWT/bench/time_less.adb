with Ada.Real_Time; use Ada.Real_Time;
with Ada.Text_IO;   use Ada.Text_IO;
with BWT;           use BWT;
with BWT.Rotations;

procedure Time_Less is
   procedure Time
     (Label : String; S : String; A, B : Rotation; Reps : Positive)
   is
      Start : constant Ada.Real_Time.Time := Clock;
      Count : Natural := 0;
      Left  : Rotation := A;
   begin
      for I in 1 .. Reps loop
         Left.Offset := I mod A.Length;
         if Rotations.Less (S, Left, B) then
            Count := Count + 1;
         end if;
      end loop;
      Put_Line
        (Label
         & Duration'Image (To_Duration (Clock - Start))
         & Natural'Image (Count));
   end Time;
   Text : String (1 .. 1024) := (others => 'a');
begin
   Time ("tie, periods 3 and 6", Text, (1, 3, 0), (513, 6, 0), 500000);
   Time
     ("tie, periods 1024 and 1024", Text, (1, 1024, 0), (1, 1024, 0), 50000);
   Text (514 .. 1024) := (others => 'z');
   Time
     ("first-letter mismatch, periods 233 and 377",
      Text,
      (1, 233, 0),
      (514, 377, 0),
      5000000);
   Text := (others => 'a');
   Text (377) := 'z';
   Time
     ("late mismatch, periods 377 and 3",
      Text,
      (1, 377, 0),
      (514, 3, 0),
      1000000);
end Time_Less;
