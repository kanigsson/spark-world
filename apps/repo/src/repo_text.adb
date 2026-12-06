package body Repo_Text
  with SPARK_Mode
is
   function Find (Text, Pattern : String; From, Stop : Offset) return Offset is
   begin
      for I in From .. Stop - 1 loop
         if Matches (Text, Pattern, I, Stop) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (for all J in From .. I => not Matches (Text, Pattern, J, Stop));
      end loop;
      return Stop;
   end Find;

   procedure Page
     (Text, Pattern : String;
      From, Stop    : Offset;
      Hits          : out Hit_Array;
      Used          : out Natural;
      Resume        : out Offset)
   is
      Hit : Offset;
   begin
      Hits := (others => 0);
      Used := 0;
      Resume := From;
      while Used < Hits'Length loop
         pragma Loop_Invariant (Resume in From .. Stop);
         pragma Loop_Invariant (Used <= Hits'Length);
         pragma
           Loop_Invariant
             (Resume = (if Used = 0 then From else Hits (Used) + 1));
         pragma
           Loop_Invariant
             (for all I in 1 .. Used =>
                Hits (I) in From .. Stop - 1
                and then (if I > 1 then Hits (I) > Hits (I - 1))
                and then Hits (I)
                         = Find
                             (Text,
                              Pattern,
                              (if I = 1 then From else Hits (I - 1) + 1),
                              Stop));
         pragma Loop_Variant (Increases => Used);
         Hit := Find (Text, Pattern, Resume, Stop);
         if Hit = Stop then
            Resume := Stop;
            return;
         end if;
         Used := Used + 1;
         Hits (Used) := Hit;
         Resume := Hit + 1;
      end loop;
   end Page;

   function Line_At (Text : String; Pos : Offset) return Positive is
      Count : Offset := 0;
   begin
      for I in 1 .. Pos loop
         pragma Loop_Invariant (Count = Line_Feeds (Text, I - 1));
         if Text (I) = ASCII.LF then
            Count := Count + 1;
         end if;
      end loop;
      return Count + 1;
   end Line_At;

   function Advance
     (Text : String; From : Offset; Count : Natural) return Offset
   is
      Seen : Offset := 0;
      Pos  : Offset := From;
   begin
      while Pos < Text'Length and then Seen < Count loop
         pragma Loop_Invariant (Pos in From .. Text'Length);
         pragma
           Loop_Invariant
             (Seen = Line_Feeds (Text, Pos) - Line_Feeds (Text, From));
         pragma Loop_Invariant (Seen <= Count);
         pragma
           Loop_Invariant
             (if Pos > From
                then
                  Line_Feeds (Text, Pos - 1) - Line_Feeds (Text, From)
                  < Count);
         pragma
           Loop_Invariant
             (if Pos > From and then Seen = Count then Text (Pos) = ASCII.LF);
         pragma Loop_Variant (Increases => Pos);
         Pos := Pos + 1;
         if Text (Pos) = ASCII.LF then
            Seen := Seen + 1;
         end if;
      end loop;
      return Pos;
   end Advance;

   function Replace
     (Text : String; First, Stop : Offset; Bytes : String) return String
   is
      Result :
        constant String (1 .. Text'Length - (Stop - First) + Bytes'Length) :=
          Text (1 .. First) & Bytes & Text (Stop + 1 .. Text'Last);
   begin
      return Result;
   end Replace;
end Repo_Text;
