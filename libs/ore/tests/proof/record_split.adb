with Ore.Records; use Ore.Records;

--  Splitting a read at any byte preserves the first record. Apply again
--  to the unread suffix after each delimiter or at the next block boundary.

procedure Record_Split (Data : String; Cut : Natural; Delimiter : Character)
with
  SPARK_Mode,
  Ghost => Static,
  Pre   => Cut >= Data'First - 1 and then Cut < Data'Last,
  Post  =>
    (declare
       Left  : constant Fragment := Scan (Data (Data'First .. Cut), Delimiter);
       Right : constant Fragment :=
         Scan (Data (Cut + 1 .. Data'Last), Delimiter);
     begin
       Scan (Data, Delimiter)
       = (if Left.Terminated
          then Left
          else Fragment'(Left.Count + Right.Count, Right.Terminated)))
is
   Whole : constant Fragment := Scan (Data, Delimiter);
   Left  : constant Fragment := Scan (Data (Data'First .. Cut), Delimiter);
   Right : constant Fragment := Scan (Data (Cut + 1 .. Data'Last), Delimiter);
begin
   if Left.Terminated then
      pragma Assert (Whole.Count = Left.Count);
   else
      pragma Assert (Whole.Count >= Left.Count);
      pragma Assert (Whole.Count - Left.Count = Right.Count);
   end if;
end Record_Split;
