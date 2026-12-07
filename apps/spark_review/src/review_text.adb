package body Review_Text
  with SPARK_Mode
is
   procedure Append
     (Output : in out String; Last : in out Natural; Chunk : String)
   with
     Pre  =>
       Output'First = 1
       and then Output'Last = Output'Length
       and then Output'Length <= 1 + 4 * Max_Input
       and then Last <= Output'Length
       and then Chunk'Length <= Output'Length - Last,
     Post =>
       Last = Last'Old + Chunk'Length
       and then Output (1 .. Last) = Output'Old (1 .. Last'Old) & Chunk
   is
   begin
      Output (Last + 1 .. Last + Chunk'Length) := Chunk;
      Last := Last + Chunk'Length;
   end Append;

   procedure Escape (Text : String; Output : out String; Last : out Natural) is
   begin
      Output := (others => ' ');
      Last := 0;
      for I in Text'Range loop
         Append (Output, Last, Piece (Text (I)));
         pragma Loop_Invariant (Last <= 4 * I);
         pragma Loop_Invariant (Output (1 .. Last) = Model (Text, I));
      end loop;
   end Escape;
   procedure Line_Image
     (Raw        : String;
      Prefix     : Character;
      Output     : out String;
      Last       : out Natural;
      Missing_LF : out Boolean) is
   begin
      Output := (others => ' ');
      Last := 0;
      Append (Output, Last, (1 => Prefix));
      Missing_LF := Raw (Raw'Last) /= ASCII.LF;
      for I in 1 .. Body_Length (Raw) loop
         Append (Output, Last, Piece (Raw (I)));
         pragma Loop_Invariant (Last <= 1 + 4 * I);
         pragma Loop_Invariant (Output (1 .. Last) = Prefix & Model (Raw, I));
      end loop;
   end Line_Image;
end Review_Text;
