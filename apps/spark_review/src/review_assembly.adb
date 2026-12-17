with Ada.Unchecked_Deallocation;

package body Review_Assembly
  with SPARK_Mode
is
   type String_Ref is access String;
   procedure Free is new Ada.Unchecked_Deallocation (String, String_Ref);

   function Safe (Text : String) return String is
      Output : String_Ref := new String'(1 .. 4 * Text'Length => ' ');
      Last   : Natural;
   begin
      Review_Text.Escape (Normalize (Text), Output.all, Last);
      return Result : constant String := Output (1 .. Last) do
         Free (Output);
      end return;
   end Safe;

   procedure Put (Output : in out Rows; Last : in out Natural; Chunk : Rows)
   with
     Pre  =>
       Output'First = 1
       and then Output'Last < Natural'Last
       and then Last <= Output'Length
       and then Chunk'First = 1
       and then Chunk'Last = Chunk'Length
       and then Chunk'Length <= Output'Length - Last,
     Post =>
       Last = Last'Old + Chunk'Length
       and then Same (Output (1 .. Last), Output'Old (1 .. Last'Old) & Chunk)
   is
   begin
      Output (Last + 1 .. Last + Chunk'Length) := Chunk;
      Last := Last + Chunk'Length;
   end Put;

   --  Appending one edit extends the current hunk, leaving the preceding
   --  headers and hunks unchanged. This is associativity of concatenation.
   procedure Extend (Result, Prefix, Part, Tail : Rows)
   with
     Ghost,
     Pre  =>
       Prefix'First = 1
       and then Part'First = 1
       and then Tail'First = 1
       and then Part'Length <= Natural'Last - Prefix'Length
       and then Tail'Length <= Natural'Last - Prefix'Length - Part'Length
       and then Same (Result, (Prefix & Part) & Tail),
     Post => Same (Result, Prefix & (Part & Tail))
   is
   begin
      null;
   end Extend;

   procedure Build_File
     (Info          : File_Info;
      Old, New_Text : String;
      A, B          : Text_Lines.Boundaries;
      S             : Script;
      H             : Hunks;
      Output        : out Rows;
      Last          : out Natural)
   is
      procedure Monotone (N : Positive)
      with
        Ghost,
        Pre  =>
          S'First = 1
          and then S'Length <= 2 * Review_Text.Max_Input
          and then Ordered (S, H)
          and then N in H'Range,
        Post => Budget (S, H, N) <= Budget (S, H, H'Length)
      is
      begin
         for K in N .. H'Last loop
            pragma Loop_Invariant (Budget (S, H, N) <= Budget (S, H, K));
         end loop;
      end Monotone;

      procedure Add_Run (G : Hunk)
      with
        Pre  =>
          Valid_Input (Old, New_Text, A, B, S)
          and then Output'First = 1
          and then Output'Length <= 4 + 6 * Review_Text.Max_Input
          and then Valid_Run (S, G)
          and then Last <= Output'Length
          and then 1 + 2 * (G.Last + 1 - G.First) <= Output'Length - Last,
        Post =>
          Last <= Last'Old + 1 + 2 * (G.Last + 1 - G.First)
          and then Last <= Output'Length
          and then Same
                     (Output (1 .. Last),
                      Output'Old (1 .. Last'Old)
                      & Run_Model (Old, New_Text, A, B, S, G, G.Last))
      is
         Prefix : constant Rows := Output (1 .. Last)
         with Ghost;
         Before : constant Natural := Last
         with Ghost;
      begin
         Put (Output, Last, [Heading (S, G)]);
         for I in G.First .. G.Last loop
            Put (Output, Last, Source (S (I), Old, New_Text, A, B));
            Extend
              (Output (1 .. Last),
               Prefix,
               Run_Model (Old, New_Text, A, B, S, G, I - 1),
               Source (S (I), Old, New_Text, A, B));
            pragma Loop_Invariant (Last <= Before + 1 + 2 * (I + 1 - G.First));
            pragma Loop_Invariant (Last <= Output'Length);
            pragma
              Loop_Invariant
                (Same
                   (Output (1 .. Last),
                    Prefix & Run_Model (Old, New_Text, A, B, S, G, I)));
         end loop;
      end Add_Run;
   begin
      Output := [others => Empty_Row];
      Last := 0;
      Put (Output, Last, Headers (Info));
      for N in H'Range loop
         Monotone (N);
         Add_Run (H (N));
         pragma
           Assert
             (Same
                (Output (1 .. Last),
                 File_Model (Info, Old, New_Text, A, B, S, H, N - 1)
                 & Run_Model (Old, New_Text, A, B, S, H (N), H (N).Last)));
         pragma Loop_Invariant (Last <= 4 + Budget (S, H, N));
         pragma Loop_Invariant (Last <= Output'Length);
         pragma
           Loop_Invariant
             (Same
                (Output (1 .. Last),
                 File_Model (Info, Old, New_Text, A, B, S, H, N)));
      end loop;
   end Build_File;

   function Capacity (S : Script; H : Hunks) return Natural is
      Result : Natural := 4;
   begin
      for N in H'Range loop
         Result := Result + 1 + 2 * (H (N).Last + 1 - H (N).First);
         pragma Loop_Invariant (Result = 4 + Budget (S, H, N));
      end loop;
      return Result;
   end Capacity;

   function Message_End (Message : String) return Natural is
      N : Natural := Message'Length;
   begin
      while N > 0 and then Message (N) = ASCII.LF loop
         pragma Loop_Invariant (N <= Message'Last);
         pragma
           Loop_Invariant
             (for all I in N + 1 .. Message'Last => Message (I) = ASCII.LF);
         pragma Loop_Variant (Decreases => N);
         N := N - 1;
      end loop;
      return N;
   end Message_End;

   procedure Build_Message
     (Message : String; Ends : out Text_Lines.Boundaries; Output : out Rows)
   with
     Pre  =>
       Message'First = 1
       and then Message'Length <= Review_Text.Max_Input
       and then Ends'First = 0
       and then Ends'Last
                = Text_Lines.Line_Count
                    (Message (Message'First .. Message_End (Message)))
       and then Ends'Last <= Message'Length
       and then Output'First = 1
       and then Output'Length = (if Ends'Last = 0 then 0 else Ends'Last + 1),
     Post =>
       Text_Lines.Frames
         (Message (Message'First .. Message_End (Message)), Ends)
       and then Indexed (Message, Ends)
       and then (for all I in 1 .. Ends'Last =>
                   Output (I) = Message_Row (Message, Ends, I))
       and then (if Ends'Last > 0 then Output (Output'Last) = Empty_Row)
   is
   begin
      Text_Lines.Split
        (Message (Message'First .. Message_End (Message)), Ends);
      pragma Assert (Indexed (Message, Ends));
      Output := [others => Empty_Row];
      for I in 1 .. Ends'Last loop
         Output (I) := Message_Row (Message, Ends, I);
         pragma Loop_Invariant (Output (Output'Last) = Empty_Row);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Output (J) = Message_Row (Message, Ends, J));
      end loop;
   end Build_Message;

   function Size (Files : Changes) return Long_Long_Integer is
      Result : Long_Long_Integer := 0;
   begin
      for N in Files'Range loop
         Result := Result + Long_Long_Integer (Files (N).Last);
         pragma Loop_Invariant (Result = Count_Rows (Files, N));
         pragma
           Loop_Invariant
             (for all I in 0 .. N => Count_Rows (Files, I) <= Result);
      end loop;
      return Result;
   end Size;

   procedure Join (Message : Rows; Files : Changes; Output : out Rows)
   with
     Pre  =>
       Message'First = 1
       and then Message'Last = Message'Length
       and then Room (Message'Length, Files)
       and then Output'First = 1
       and then Output'Last = Output'Length
       and then Long_Long_Integer (Output'Length)
                = Long_Long_Integer (Message'Length)
                  + Count_Rows (Files, Files'Length),
     Post => Same (Output, Document_Model (Message, Files, Files'Length))
   is
      Last : Natural := 0;
   begin
      Output := [others => Empty_Row];
      Put (Output, Last, Message);
      for N in Files'Range loop
         pragma
           Loop_Invariant
             (Long_Long_Integer (Last)
                = Long_Long_Integer (Message'Length)
                  + Count_Rows (Files, N - 1));
         pragma Loop_Invariant (Last <= Output'Length);
         pragma
           Loop_Invariant
             (Same
                (Output (1 .. Last), Document_Model (Message, Files, N - 1)));
         pragma
           Assert (Count_Rows (Files, N) <= Count_Rows (Files, Files'Length));
         pragma
           Assert
             (Count_Rows (Files, N)
                = Count_Rows (Files, N - 1)
                  + Long_Long_Integer (Files (N).Last));
         Put (Output, Last, Files (N).Items (1 .. Files (N).Last));
      end loop;
   end Join;

   procedure Serialize
     (Items : Rows; Bytes : out Unbounded_String; Written : out Natural)
   with
     Pre  => Items'First = 1,
     Post =>
       Written <= Items'Length
       and then Length (Bytes) <= Max_Bytes
       and then Byte_Count (Items, Written) <= Max_Bytes
       and then To_String (Bytes) = Byte_Model (Items, Written)
       and then (if Written < Items'Length
                 then
                   Length (Items (Written + 1).Text)
                   >= Max_Bytes - Length (Bytes))
   is
   begin
      Bytes := To_Unbounded_String ("");
      Written := 0;
      for I in Items'Range loop
         pragma Loop_Invariant (Written = I - 1);
         pragma Loop_Invariant (Length (Bytes) <= Max_Bytes);
         pragma
           Loop_Invariant
             (Long_Long_Integer (Length (Bytes))
                = Byte_Count (Items, Written));
         pragma
           Loop_Invariant (To_String (Bytes) = Byte_Model (Items, Written));
         exit when Length (Items (I).Text) >= Max_Bytes - Length (Bytes);
         declare
            Before : constant Natural := Length (Bytes)
            with Ghost;
            Text   : constant String := To_String (Items (I).Text);
         begin
            Append (Bytes, Text);
            pragma Assert (To_String (Bytes)'Length = Before + Text'Length);
            Append (Bytes, ASCII.LF);
            pragma
              Assert (To_String (Bytes)'Length = Before + Text'Length + 1);
         end;
         Written := I;
      end loop;
   end Serialize;
   procedure Assemble
     (Message        : String;
      Files          : Changes;
      Ends           : out Text_Lines.Boundaries;
      Prefix, Output : out Rows;
      Bytes          : out Unbounded_String;
      Written        : out Natural)
   is
      --  Build_Message already establishes the full line partition.
      pragma
        Annotate
          (GNATprove,
           Hide_Info,
           "Expression_Function_Body",
           Text_Lines.Frames);
   begin
      Build_Message (Message, Ends, Prefix);
      Join (Prefix, Files, Output);
      Serialize (Output, Bytes, Written);
   end Assemble;
end Review_Assembly;
