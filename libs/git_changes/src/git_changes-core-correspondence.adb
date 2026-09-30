package body Git_Changes.Core.Correspondence
  with SPARK_Mode
is

   --  The first line at or after a run: a zero-line run names the line
   --  before it.
   function Start (First, Count : Line_Value) return Natural
   is (if Count = 0 then First + 1 else First)
   with Post => Start'Result <= Max_Line + 1;

   function Map
     (Regions : Region_Array;
      Line    : Positive;
      Way     : Direction;
      Limit   : Line_Value := Max_Line) return Mapping
   is
      --  The last unchanged line pair passed so far: a line at or after
      --  From_Anchor on the source side maps to the same distance past
      --  To_Anchor. Before any region, every line maps to itself.
      From_Anchor : Natural := 1;
      To_Anchor   : Natural := 1;
      Result      : Natural := 0;
      Exact       : Boolean := True;
      Found       : Boolean := False;

      function Clamped (Value : Natural) return Line_Value
      is (if Limit = 0
          then 0
          elsif Value < 1
          then 1
          elsif Value > Limit
          then Limit
          else Value);
   begin
      for R of Regions loop
         pragma Loop_Invariant (From_Anchor <= 2 * Max_Line + 1);
         pragma Loop_Invariant (To_Anchor <= 2 * Max_Line + 1);
         declare
            From_First : constant Line_Value :=
              (if Way = Old_To_New then R.Old_First else R.New_First);
            From_Count : constant Line_Value :=
              (if Way = Old_To_New then R.Old_Count else R.New_Count);
            To_First   : constant Line_Value :=
              (if Way = Old_To_New then R.New_First else R.Old_First);
            To_Count   : constant Line_Value :=
              (if Way = Old_To_New then R.New_Count else R.Old_Count);
            From_Start : constant Natural := Start (From_First, From_Count);
            To_Start   : constant Natural := Start (To_First, To_Count);
         begin
            exit when Line < From_Start;
            if Line < From_Start + From_Count then
               --  Inside the changed run: into the run that replaced it.
               Result :=
                 (if To_Count = 0
                  then To_Start
                  else
                    To_Start + Natural'Min (Line - From_Start, To_Count - 1));
               Exact := False;
               Found := True;
               exit;
            end if;
            From_Anchor := From_Start + From_Count;
            To_Anchor := To_Start + To_Count;
         end;
      end loop;
      if not Found then
         Result :=
           (if Line >= From_Anchor
            then To_Anchor + (Line - From_Anchor)
            else To_Anchor);
      end if;
      --  A counterpart past the end of a shorter destination is no longer
      --  the same line, whatever the regions said.
      return
        (Line  => Clamped (Result),
         Exact => Exact and then Result in 1 .. Limit);
   end Map;

end Git_Changes.Core.Correspondence;
