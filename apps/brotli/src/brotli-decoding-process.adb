separate (Brotli.Decoding)
procedure Process
  (State    : in out Decoder;
   Input    : Byte_Array;
   Output   : in out Byte_Array;
   Consumed : out Natural;
   Produced : out Natural;
   Status   : out Status_Type)
is
   C           : Stream_Cursor renames State.Cursor;
   Position    : Natural := C.Bit_Offset;
   Start_Pos   : Natural;
   Flush_Start : Natural := C.Pos;
   Flushed     : Natural := 0;
   Room        : Natural;

   --  Switching blocks changes counters, never the prefix codes.
   type Counters is record
      Last, Second : Tree_Index;
      Count        : Natural range 0 .. Max_Block_Count;
   end record;

   procedure Read_Literals
     (Input                                : Byte_Array;
      Work                                 : Workspace;
      History                              : in out History_Array;
      B                                    : in out Block_State;
      Position, Pos, Insert_Len, Remaining : in out Natural;
      Room                                 : Natural;
      Status                               : out Status_Type)
   with
     Global => null,
     Inline_Always,
     Pre    =>
       History'First = 1
       and then Pos <= History'Length
       and then Room <= History'Length - Pos
       and then Insert_Len <= Remaining
       and then Block_OK (B)
       and then (for all K in Tree_Index =>
                   Valid (Work.Literal_Trees (K), 256))
       and then History (1 .. Pos)'Initialized,
     Post   =>
       Block_OK (B)
       and then B.N = B.N'Old
       and then Position >= Position'Old
       and then Pos >= Pos'Old
       and then Pos - Pos'Old <= Room
       and then Pos - Pos'Old <= Insert_Len'Old
       and then Insert_Len = Insert_Len'Old - (Pos - Pos'Old)
       and then Remaining = Remaining'Old - (Pos - Pos'Old)
       and then History (1 .. Pos)'Initialized
       and then (if Status /= OK then Insert_Len > 0)
       and then (if Status = OK
                 then Pos - Pos'Old = Natural'Min (Insert_Len'Old, Room));

   procedure Read_Literals
     (Input                                : Byte_Array;
      Work                                 : Workspace;
      History                              : in out History_Array;
      B                                    : in out Block_State;
      Position, Pos, Insert_Len, Remaining : in out Natural;
      Room                                 : Natural;
      Status                               : out Status_Type)
   is
      Limit          : constant Natural := Natural'Min (Insert_Len, Room);
      Start          : constant Natural := Pos;
      Saved_Position : Natural;
      Before         : Counters;
      Id             : Tree_Index;
      Value          : Symbol := 0;
   begin
      Status := OK;
      while Pos - Start < Limit loop
         pragma Loop_Invariant (Block_OK (B));
         pragma Loop_Invariant (B.N = B.N'Loop_Entry);
         pragma Loop_Invariant (Pos >= Start and then Pos - Start <= Limit);
         pragma
           Loop_Invariant (Insert_Len = Insert_Len'Loop_Entry - (Pos - Start));
         pragma
           Loop_Invariant (Remaining = Remaining'Loop_Entry - (Pos - Start));
         pragma Loop_Invariant (Position >= Position'Loop_Entry);
         pragma Loop_Invariant (History (1 .. Pos)'Initialized);
         pragma Loop_Variant (Increases => Pos);
         Saved_Position := Position;
         Before := (B.Last, B.Second, B.Count);
         Next_Symbol_Of (Input, Position, B, Status);
         if Status = OK then
            Id :=
              Work.Literal_Map
                (B.Last
                 * 64
                 + Literal_Context
                     (Work.Modes (B.Last),
                      Byte_Before (Byte_Array (History (1 .. Pos)), Pos, 1),
                      Byte_Before (Byte_Array (History (1 .. Pos)), Pos, 2)));
            Read_Symbol
              (Input, Position, Work.Literal_Trees (Id), 256, Value, Status);
         end if;
         if Status /= OK then
            if Status = Truncated_Input then
               Position := Saved_Position;
               B.Last := Before.Last;
               B.Second := Before.Second;
               B.Count := Before.Count;
            end if;
            return;
         end if;
         History (Pos + 1) := Byte (Value);
         Pos := Pos + 1;
         Insert_Len := Insert_Len - 1;
         Remaining := Remaining - 1;
      end loop;
   end Read_Literals;

   --  Explicit Step lets the hot loop specialize this shared implementation
   --  to a constant phase. The driver still uses the general dispatcher.
   procedure Advance
     (Work     : in out Workspace;
      History  : in out History_Array;
      Blocks   : in out Block_States;
      C        : in out Stream_Cursor;
      Input    : Byte_Array;
      Position : in out Natural;
      Room     : Natural;
      Status   : out Status_Type;
      Step     : Phase;
      Word     : in out Dictionary.Word_Buffer)
   with
     Global => null,
     Inline_Always,
     Pre    =>
       Valid_Cursor (Work, History, Blocks, C)
       and then C.Step = Step
       and then Input'Length <= Natural'Last / 8
       and then C.Pos < History_Size
       and then Room <= History_Size - C.Pos
       and then Position mod 8 = C.Bit_Offset
       and then C.Step not in Finished | Failed,
     Post   =>
       Valid_Cursor (Work, History, Blocks, C)
       and then C.Step /= Failed
       and then Position >= Position'Old
       and then C.Bit_Offset = Position mod 8
       and then C.Pos >= C.Pos'Old
       and then C.Pos - C.Pos'Old <= Room
       and then (if Step
                    not in Literals | Back_Copy | Dictionary_Copy | Raw_Copy
                 then C.Pos = C.Pos'Old)
       and then (if Step in Command_Header .. Dictionary_Copy
                 then
                   C.Pos - C.Pos'Old <= C.Remaining'Old
                   and then C.Remaining = C.Remaining'Old - (C.Pos - C.Pos'Old)
                   and then C.Step
                            in Command_Header .. Dictionary_Copy
                             | Meta_Header
                             | Final_Padding
                   and then (if C.Step in Meta_Header | Final_Padding
                             then C.Remaining = 0))
       and then (if Status = OK
                 then
                   (case Step is
                      when Command_Header              => C.Step = Literals,
                      when Literals                    =>
                        (if C.Pos - C.Pos'Old < Room
                         then
                           C.Step
                           in Distance_Header | Meta_Header | Final_Padding),
                      when Distance_Header             =>
                        C.Step in Back_Copy | Dictionary_Copy | Command_Header,
                      when Back_Copy | Dictionary_Copy =>
                        (if C.Pos - C.Pos'Old < Room
                         then
                           C.Step
                           in Command_Header | Meta_Header | Final_Padding),
                      when others                      => True))
       and then (if Status = OK and then C.Step /= Finished
                 then
                   Position > Position'Old
                   or else C.Remaining < C.Remaining'Old
                   or else (C.Remaining = C.Remaining'Old
                            and then (C.Stalled > C.Stalled'Old
                                      or else (C.Stalled = C.Stalled'Old
                                               and then Phase'Pos (C.Step)
                                                        > Phase'Pos
                                                            (C.Step'Old)))));

   procedure Advance
     (Work     : in out Workspace;
      History  : in out History_Array;
      Blocks   : in out Block_States;
      C        : in out Stream_Cursor;
      Input    : Byte_Array;
      Position : in out Natural;
      Room     : Natural;
      Status   : out Status_Type;
      Step     : Phase;
      Word     : in out Dictionary.Word_Buffer)
   is
      Saved_Bit            : constant Natural := Position;
      Start_Pos            : constant Natural := C.Pos;
      Saved_Category       : constant Category :=
        (if Step = Distance_Header then Distance else Command);
      Saved                : constant Counters :=
        (Blocks (Saved_Category).Last,
         Blocks (Saved_Category).Second,
         Blocks (Saved_Category).Count);
      Count, Extra, Length : Natural;
      Kind                 : Meta_Block_Kind;
      Cmd                  : Symbol := 0;
      Dist_Code            : Symbol;
      Cell_Index           : Natural range 0 .. 10;
      R                    : Cell;
      Ins_Code, Cpy_Code   : Length_Code;
      Tree_Id              : Tree_Index;
      Dist                 : Positive;
      Max_Dist             : Natural;
      Word_Valid           : Boolean;
   begin
      Status := OK;
      case Step is
         when Window_Header                          =>
            Read_Window_Bits (Input, Position, C.Window, Status);
            if Status = OK then
               C.Step := Meta_Header;
            end if;

         when Meta_Header                            =>
            Read_Header
              (Input,
               Position,
               C.Is_Last,
               Kind,
               Length,
               Status,
               Streaming => True);
            if Status = OK then
               C.Remaining := Length;
               case Kind is
                  when Last_Empty   =>
                     C.Step := Final_Padding;

                  when Metadata     =>
                     C.Step := Skip_Metadata;

                  when Uncompressed =>
                     Skip_Padding (Input, Position, Status);
                     if Status = OK then
                        C.Step := Raw_Copy;
                     end if;

                  when Compressed   =>
                     C.Step := Compressed_Header;
               end case;
            end if;

         when Compressed_Header                      =>
            Read_Compressed_Header
              (Input, Work, Position, Blocks, C.NPostfix, C.NDirect, Status);
            if Status = OK then
               C.Step := Command_Header;
            end if;

         when Command_Header                         =>
            Next_Symbol_Of (Input, Position, Blocks (Command), Status);
            if Status = OK then
               Read_Symbol
                 (Input,
                  Position,
                  Work.Command_Trees (Blocks (Command).Last),
                  Max_Alphabet,
                  Cmd,
                  Status);
            end if;
            if Status = OK then
               Cell_Index := Cmd / 64;
               R := (if Cell_Index >= 2 then Cell_Index - 2 else Cell_Index);
               Ins_Code := Insert_High (R) * 8 + (Cmd / 8) mod 8;
               Cpy_Code := Copy_High (R) * 8 + Cmd mod 8;
               Read (Input, Position, Insert_Extra (Ins_Code), Extra, Status);
               if Status = OK then
                  C.Insert_Len := Insert_Base (Ins_Code) + Extra;
                  Read (Input, Position, Copy_Extra (Cpy_Code), Extra, Status);
                  if Status = OK then
                     C.Copy_Len := Copy_Base (Cpy_Code) + Extra;
                     C.Implicit := Cell_Index < 2;
                     if C.Insert_Len > C.Remaining then
                        Status := Invalid_Command_Length;
                     else
                        C.Step := Literals;
                     end if;
                  end if;
               end if;
            end if;

         when Literals                               =>
            if C.Insert_Len = 0 then
               C.Step := Distance_Header;
            elsif Room = 0 then
               Status := Need_Output;
            else
               Read_Literals
                 (Input,
                  Work,
                  History,
                  Blocks (Literal),
                  Position,
                  C.Pos,
                  C.Insert_Len,
                  C.Remaining,
                  Room,
                  Status);
               if Status = OK and then C.Insert_Len = 0 then
                  C.Step := Distance_Header;
               end if;
            end if;

         when Distance_Header                        =>
            Dist_Code := 0;
            Dist := C.Ring (C.Ring_Last);
            if not C.Implicit then
               Next_Symbol_Of (Input, Position, Blocks (Distance), Status);
               if Status = OK then
                  Tree_Id :=
                    Work.Distance_Map
                      (Blocks (Distance).Last
                       * 4
                       + (if C.Copy_Len >= 5 then 3 else C.Copy_Len - 2));
                  Read_Symbol
                    (Input,
                     Position,
                     Work.Distance_Trees (Tree_Id),
                     Distance_Alphabet (C.NPostfix, C.NDirect),
                     Dist_Code,
                     Status);
               end if;
               if Status = OK then
                  Decode_Distance
                    (Input,
                     Position,
                     Dist_Code,
                     C.NPostfix,
                     C.NDirect,
                     C.Ring,
                     C.Ring_Last,
                     Dist,
                     Status);
               end if;
            end if;
            if Status = OK then
               Max_Dist := Natural'Min (C.Pos, C.Window);
               if Dist > Max_Dist then
                  if C.Copy_Len not in Dictionary.Word_Length then
                     Status := Invalid_Dictionary_Reference;
                  else
                     Dictionary.Transform_Word
                       (C.Copy_Len,
                        Dist - Max_Dist - 1,
                        Word,
                        C.Word_Last,
                        Word_Valid);
                     if not Word_Valid then
                        Status := Invalid_Dictionary_Reference;
                     elsif C.Word_Last > C.Remaining then
                        Status := Invalid_Command_Length;
                     else
                        C.Word_Pos := 0;
                        C.Step := Dictionary_Copy;
                     end if;
                  end if;
               elsif C.Copy_Len > C.Remaining then
                  Status := Invalid_Command_Length;
               else
                  C.Dist := Dist;
                  if Dist_Code /= 0 then
                     C.Ring_Last := (C.Ring_Last + 1) mod 4;
                     C.Ring (C.Ring_Last) := Dist;
                  end if;
                  C.Step := Back_Copy;
               end if;
            end if;

         when Back_Copy | Dictionary_Copy | Raw_Copy =>
            Count :=
              (case Step is
                 when Back_Copy       => C.Copy_Len,
                 when Dictionary_Copy => C.Word_Last - C.Word_Pos,
                 when others          => C.Remaining);
            Count := Natural'Min (Count, Room);
            if Count = 0 then
               Status := Need_Output;
            elsif Step = Back_Copy then
               Copy_Back (Byte_Array (History), C.Pos, C.Dist, Count);
               C.Copy_Len := C.Copy_Len - Count;
            elsif Step = Dictionary_Copy then
               History (C.Pos + 1 .. C.Pos + Count) :=
                 History_Array (Word (C.Word_Pos + 1 .. C.Word_Pos + Count));
               C.Pos := C.Pos + Count;
               C.Word_Pos := C.Word_Pos + Count;
            else
               Count := Natural'Min (Count, Bytes_Left (Input, Position));
               if Count = 0 then
                  Status := Truncated_Input;
               else
                  History (C.Pos + 1 .. C.Pos + Count) :=
                    History_Array
                      (Input
                         (Input'First
                          + Position / 8
                          .. Input'First + Position / 8 + Count - 1));
                  C.Pos := C.Pos + Count;
                  Position := Position + 8 * Count;
               end if;
            end if;
            if Status = OK then
               C.Remaining := C.Remaining - Count;
               if (Step = Back_Copy and then C.Copy_Len = 0)
                 or else (Step = Dictionary_Copy
                          and then C.Word_Pos = C.Word_Last)
               then
                  C.Step := Command_Header;
               end if;
            end if;

         when Skip_Metadata                          =>
            Count := Natural'Min (C.Remaining, Bytes_Left (Input, Position));
            Position := Position + 8 * Count;
            C.Remaining := C.Remaining - Count;
            if C.Remaining > 0 then
               Status := Truncated_Input;
            end if;

         when Final_Padding                          =>
            Skip_Padding (Input, Position, Status);
            if Status = OK then
               C.Step := Finished;
            end if;

         when Finished | Failed                      =>
            null;
      end case;

      if Status = Truncated_Input then
         --  Completed literal symbols and raw/metadata bytes stay committed.
         --  Other readers roll back their incomplete token and block switch.
         if Step not in Raw_Copy | Skip_Metadata | Literals then
            Position := Saved_Bit;
            if Step in Command_Header | Distance_Header then
               Blocks (Saved_Category).Last := Saved.Last;
               Blocks (Saved_Category).Second := Saved.Second;
               Blocks (Saved_Category).Count := Saved.Count;
            end if;
         end if;
         Status := Need_Input;
      end if;
      Count := C.Pos - Start_Pos;
      if Step not in Back_Copy | Dictionary_Copy then
         C.Bit_Offset := Position mod 8;
      end if;
      if Status /= OK then
         return;
      end if;
      if Step = Distance_Header
        and then C.Step = Dictionary_Copy
        and then C.Word_Last = 0
      then
         C.Step := Command_Header;
         if Position = Saved_Bit then
            if C.Stalled = Max_Stalled_Commands then
               Status := No_Progress;
               return;
            end if;
            C.Stalled := C.Stalled + 1;
         else
            C.Stalled := 0;
         end if;
      elsif Count > 0 or else Position > Saved_Bit then
         C.Stalled := 0;
      end if;
      if Step
         in Meta_Header
          | Literals
          | Back_Copy
          | Dictionary_Copy
          | Raw_Copy
          | Skip_Metadata
        and then C.Remaining = 0
        and then C.Step
                 in Command_Header .. Dictionary_Copy
                  | Raw_Copy
                  | Skip_Metadata
      then
         C.Step := (if C.Is_Last then Final_Padding else Meta_Header);
      end if;
   end Advance;

   --  Common case: the complete back-reference fits this batch. Avoid the
   --  partial-copy bookkeeping; Copy_Back remains the shared LZ primitive.
   procedure Complete_Copy
     (Work    : Workspace;
      History : in out History_Array;
      Blocks  : Block_States;
      C       : in out Stream_Cursor)
   with
     Global => null,
     Inline_Always,
     Pre    =>
       Valid_Cursor (Work, History, Blocks, C)
       and then C.Step = Back_Copy
       and then C.Copy_Len > 0
       and then C.Copy_Len <= History_Size - C.Pos,
     Post   =>
       Valid_Cursor (Work, History, Blocks, C)
       and then C.Pos = C.Pos'Old + C.Copy_Len'Old
       and then C.Remaining = C.Remaining'Old - C.Copy_Len'Old
       and then C.Bit_Offset = C.Bit_Offset'Old
       and then C.Step in Command_Header | Meta_Header | Final_Padding
       and then (if C.Step in Meta_Header | Final_Padding
                 then C.Remaining = 0);

   procedure Complete_Copy
     (Work    : Workspace;
      History : in out History_Array;
      Blocks  : Block_States;
      C       : in out Stream_Cursor)
   is
      --  Only the contract needs the tree/block validity context.
      pragma Unreferenced (Work, Blocks);
      Length : constant Positive := C.Copy_Len;
   begin
      Copy_Back (Byte_Array (History), C.Pos, C.Dist, Length);
      C.Remaining := C.Remaining - Length;
      C.Copy_Len := 0;
      C.Stalled := 0;
      C.Step :=
        (if C.Remaining = 0
         then (if C.Is_Last then Final_Padding else Meta_Header)
         else Command_Header);
   end Complete_Copy;

   --  Constant phases remove the jump table in the hot loop. A local cursor
   --  cannot alias history writes, and is committed once at a pause/block end.
   procedure Commands
     (Work     : in out Workspace;
      History  : in out History_Array;
      Blocks   : in out Block_States;
      C        : in out Stream_Cursor;
      Input    : Byte_Array;
      Position : in out Natural;
      Room     : Positive;
      Status   : out Status_Type;
      Word     : in out Dictionary.Word_Buffer)
   with
     Global => null,
     --  Measured: keeping the hot loop out of the driver preserves its
     --  register allocation and local-cursor non-aliasing advantage.
     No_Inline,
     Pre    =>
       Valid_Cursor (Work, History, Blocks, C)
       and then C.Step in Command_Header .. Dictionary_Copy
       and then Input'Length <= Natural'Last / 8
       and then C.Pos < History_Size
       and then Room <= History_Size - C.Pos
       and then Position mod 8 = C.Bit_Offset,
     Post   =>
       Valid_Cursor (Work, History, Blocks, C)
       and then C.Step /= Failed
       and then Position >= Position'Old
       and then C.Bit_Offset = Position mod 8
       and then C.Pos >= C.Pos'Old
       and then C.Pos - C.Pos'Old <= Room
       and then C.Pos - C.Pos'Old <= C.Remaining'Old
       and then C.Remaining = C.Remaining'Old - (C.Pos - C.Pos'Old)
       and then (if Status = OK then C.Pos > C.Pos'Old);

   procedure Commands
     (Work     : in out Workspace;
      History  : in out History_Array;
      Blocks   : in out Block_States;
      C        : in out Stream_Cursor;
      Input    : Byte_Array;
      Position : in out Natural;
      Room     : Positive;
      Status   : out Status_Type;
      Word     : in out Dictionary.Word_Buffer)
   is
      X                 : Stream_Cursor := C;
      Start             : constant Natural := C.Pos;
      Initial_Remaining : constant Natural := C.Remaining;
      Initial_Bit       : constant Natural := Position;
   begin
      Status := OK;
      --  Resume a command paused by the previous input/output boundary. This
      --  dispatcher is cold: the steady-state loop below always starts with
      --  a command header and needs no phase test before reading it.
      while X.Step in Literals .. Dictionary_Copy and then X.Pos - Start < Room
      loop
         pragma Loop_Invariant (Valid_Cursor (Work, History, Blocks, X));
         pragma
           Loop_Invariant
             (X.Step
              in Command_Header .. Dictionary_Copy
               | Meta_Header
               | Final_Padding);
         pragma
           Loop_Invariant
             (if X.Step in Meta_Header | Final_Padding then X.Remaining = 0);
         pragma Loop_Invariant (X.Pos >= Start and then X.Pos - Start <= Room);
         pragma Loop_Invariant (X.Pos - Start <= Initial_Remaining);
         pragma
           Loop_Invariant (X.Remaining = Initial_Remaining - (X.Pos - Start));
         pragma Loop_Invariant (Position >= Initial_Bit);
         pragma Loop_Invariant (Position mod 8 = X.Bit_Offset);
         pragma
           Loop_Variant
             (Increases => Position,
              Decreases => X.Remaining,
              Increases => X.Stalled,
              Increases => Phase'Pos (X.Step));
         Advance
           (Work,
            History,
            Blocks,
            X,
            Input,
            Position,
            Room - (X.Pos - Start),
            Status,
            X.Step,
            Word);
         exit when Status /= OK;
      end loop;
      while Status = OK
        and then X.Step = Command_Header
        and then X.Pos - Start < Room
      loop
         pragma Loop_Invariant (Valid_Cursor (Work, History, Blocks, X));
         pragma
           Loop_Invariant
             (if X.Step in Literals .. Dictionary_Copy
                then X.Pos - Start = Room);
         pragma
           Loop_Invariant
             (X.Step
              in Command_Header .. Dictionary_Copy
               | Meta_Header
               | Final_Padding);
         pragma
           Loop_Invariant
             (if X.Step in Meta_Header | Final_Padding then X.Remaining = 0);
         pragma Loop_Invariant (X.Pos >= Start and then X.Pos - Start <= Room);
         pragma Loop_Invariant (X.Pos - Start <= Initial_Remaining);
         pragma
           Loop_Invariant (X.Remaining = Initial_Remaining - (X.Pos - Start));
         pragma Loop_Invariant (Position >= Initial_Bit);
         pragma Loop_Invariant (Position mod 8 = X.Bit_Offset);
         pragma
           Loop_Variant
             (Increases => Position,
              Decreases => X.Remaining,
              Increases => X.Stalled,
              Increases => Phase'Pos (X.Step));
         Advance
           (Work,
            History,
            Blocks,
            X,
            Input,
            Position,
            Room - (X.Pos - Start),
            Status,
            Command_Header,
            Word);
         exit when Status /= OK;
         if X.Step = Literals then
            Advance
              (Work,
               History,
               Blocks,
               X,
               Input,
               Position,
               Room - (X.Pos - Start),
               Status,
               Literals,
               Word);
            exit when Status /= OK or else X.Pos - Start = Room;
         end if;
         if X.Step = Distance_Header then
            Advance
              (Work,
               History,
               Blocks,
               X,
               Input,
               Position,
               Room - (X.Pos - Start),
               Status,
               Distance_Header,
               Word);
            exit when Status /= OK;
         end if;
         if X.Step = Back_Copy then
            if X.Copy_Len > 0 and then X.Copy_Len <= Room - (X.Pos - Start)
            then
               Complete_Copy (Work, History, Blocks, X);
            else
               Advance
                 (Work,
                  History,
                  Blocks,
                  X,
                  Input,
                  Position,
                  Room - (X.Pos - Start),
                  Status,
                  Back_Copy,
                  Word);
               exit when Status /= OK;
            end if;
         elsif X.Step = Dictionary_Copy then
            Advance
              (Work,
               History,
               Blocks,
               X,
               Input,
               Position,
               Room - (X.Pos - Start),
               Status,
               Dictionary_Copy,
               Word);
            exit when Status /= OK;
         end if;
      end loop;
      C := X;
   end Commands;
begin
   Consumed := 0;
   Produced := 0;
   Status := OK;
   if C.Step = Failed then
      Status := C.Error;
      return;
   elsif C.Step = Finished then
      return;
   elsif Input'Length > Natural'Last / 8 then
      Status := Input_Too_Large;
      C.Step := Failed;
      C.Error := Status;
      return;
   end if;
   loop
      pragma Loop_Invariant (Valid_State (State));
      pragma Loop_Invariant (Produced <= Output'Length);
      pragma Loop_Invariant (Flushed <= Produced);
      pragma Loop_Invariant (Flush_Start <= C.Pos);
      pragma Loop_Invariant (Produced - Flushed = C.Pos - Flush_Start);
      pragma Loop_Invariant (Position mod 8 = C.Bit_Offset);
      pragma Loop_Invariant (C.Step not in Finished | Failed);
      pragma
        Loop_Variant
          (Increases => Position,
           Decreases => C.Remaining,
           Increases => C.Stalled,
           Increases => Phase'Pos (C.Step));
      if C.Pos = History_Size then
         if Produced > Flushed then
            Output (Output'First + Flushed .. Output'First + Produced - 1) :=
              Byte_Array (State.History (Flush_Start + 1 .. C.Pos));
            Flushed := Produced;
         end if;
         State.History (1 .. C.Window) :=
           State.History (C.Pos - C.Window + 1 .. C.Pos);
         C.Pos := C.Window;
         Flush_Start := C.Pos;
      end if;
      Start_Pos := C.Pos;
      Room := Natural'Min (Output'Length - Produced, History_Size - C.Pos);
      if Room > 0 and then C.Step in Command_Header .. Dictionary_Copy then
         Commands
           (State.Work,
            State.History,
            State.Blocks,
            C,
            Input,
            Position,
            Room,
            Status,
            State.Word);
      else
         Advance
           (State.Work,
            State.History,
            State.Blocks,
            C,
            Input,
            Position,
            Room,
            Status,
            C.Step,
            State.Word);
      end if;
      Produced := Produced + (C.Pos - Start_Pos);
      exit when Status /= OK or else C.Step = Finished;
   end loop;
   if Produced > Flushed then
      Output (Output'First + Flushed .. Output'First + Produced - 1) :=
        Byte_Array (State.History (Flush_Start + 1 .. C.Pos));
   end if;
   Consumed := Natural'Min (Position / 8, Input'Length);
   C.Bit_Offset := Position mod 8;
   if Status not in OK | Need_Input | Need_Output then
      C.Error := Status;
      C.Step := Failed;
   end if;
end Process;
