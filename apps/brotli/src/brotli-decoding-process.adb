separate (Brotli.Decoding)
procedure Process
  (State    : in out Decoder;
   Input    : Byte_Array;
   Output   : in out Byte_Array;
   Consumed : out Natural;
   Produced : out Natural;
   Status   : out Status_Type)
is
   Position    : Natural := State.Bit_Offset;
   Start_Pos   : Natural;
   Flush_Start : Natural := State.Pos;
   Flushed     : Natural := 0;
   Room        : Natural;

   --  A failed transaction restores only mutable block counters, not trees.
   --  Switching blocks never modifies their prefix codes.
   type Counters is record
      Last, Second : Tree_Index;
      Count        : Natural range 0 .. Max_Block_Count;
   end record;
   --  Batch literals: the outer state machine and the output copy run once
   --  per insert, not once per byte. Only the final incomplete symbol rolls
   --  back; all preceding literals are committed even on Need_Input.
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

   --  One state transition, with a modular progress contract. Keeping the
   --  large format case out of the driver loop avoids multiplying all its
   --  paths through the history-compaction and output-flush proofs.
   procedure Advance
     (State    : in out Decoder;
      Input    : Byte_Array;
      Position : in out Natural;
      Room     : Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    =>
       Valid_State (State)
       and then Input'Length <= Natural'Last / 8
       and then State.Pos < History_Size
       and then Room <= History_Size - State.Pos
       and then Position mod 8 = State.Bit_Offset
       and then State.Step not in Finished | Failed,
     Post   =>
       Valid_State (State)
       and then State.Step /= Failed
       and then Position >= Position'Old
       and then State.Bit_Offset = Position mod 8
       and then State.Pos >= State.Pos'Old
       and then State.Pos - State.Pos'Old <= Room
       and then (if Status = OK and then State.Step /= Finished
                 then
                   Position > Position'Old
                   or else (State.Remaining < State.Remaining'Old)
                   or else (State.Remaining = State.Remaining'Old
                            and then (State.Stalled > State.Stalled'Old
                                      or else (State.Stalled
                                               = State.Stalled'Old
                                               and then Phase'Pos (State.Step)
                                                        > Phase'Pos
                                                            (State
                                                               .Step'Old)))));

   procedure Advance
     (State    : in out Decoder;
      Input    : Byte_Array;
      Position : in out Natural;
      Room     : Natural;
      Status   : out Status_Type)
   is
      Saved_Bit            : constant Natural := Position;
      Start_Pos            : constant Natural := State.Pos;
      Saved_Category       : constant Category :=
        (if State.Step = Distance_Header then Distance else Command);
      Saved                : constant Counters :=
        (State.Blocks (Saved_Category).Last,
         State.Blocks (Saved_Category).Second,
         State.Blocks (Saved_Category).Count);
      Count, Extra, Length : Natural;
      Kind                 : Meta_Block_Kind;
      Cmd, Dist_Code       : Symbol := 0;
      Cell_Index           : Natural range 0 .. 10;
      R                    : Cell;
      Ins_Code, Cpy_Code   : Length_Code;
      Tree_Id              : Tree_Index;
      Dist                 : Positive;
      Max_Dist             : Natural;
      Word_Valid           : Boolean;
   begin
      Status := OK;
      case State.Step is
         when Window_Header                          =>
            Read_Window_Bits (Input, Position, State.Window, Status);
            if Status = OK then
               State.Step := Meta_Header;
            end if;

         when Meta_Header                            =>
            Read_Header
              (Input,
               Position,
               State.Is_Last,
               Kind,
               Length,
               Status,
               Streaming => True);
            if Status = OK then
               State.Remaining := Length;
               case Kind is
                  when Last_Empty   =>
                     State.Step := Final_Padding;

                  when Metadata     =>
                     State.Step := Skip_Metadata;

                  when Uncompressed =>
                     Skip_Padding (Input, Position, Status);
                     if Status = OK then
                        State.Step := Raw_Copy;
                     end if;

                  when Compressed   =>
                     State.Step := Compressed_Header;
               end case;
            end if;

         when Compressed_Header                      =>
            Read_Compressed_Header
              (Input,
               State.Work,
               Position,
               State.Blocks,
               State.NPostfix,
               State.NDirect,
               Status);
            if Status = OK then
               State.Step := Command_Header;
            end if;

         when Command_Header                         =>
            Next_Symbol_Of (Input, Position, State.Blocks (Command), Status);
            if Status = OK then
               Read_Symbol
                 (Input,
                  Position,
                  State.Work.Command_Trees (State.Blocks (Command).Last),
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
                  State.Insert_Len := Insert_Base (Ins_Code) + Extra;
                  Read (Input, Position, Copy_Extra (Cpy_Code), Extra, Status);
                  if Status = OK then
                     State.Copy_Len := Copy_Base (Cpy_Code) + Extra;
                     State.Implicit := Cell_Index < 2;
                     if State.Insert_Len > State.Remaining then
                        Status := Invalid_Command_Length;
                     else
                        State.Step := Literals;
                     end if;
                  end if;
               end if;
            end if;

         when Literals                               =>
            if State.Insert_Len = 0 then
               State.Step := Distance_Header;
            elsif Room = 0 then
               Status := Need_Output;
            else
               Read_Literals
                 (Input,
                  State.Work,
                  State.History,
                  State.Blocks (Literal),
                  Position,
                  State.Pos,
                  State.Insert_Len,
                  State.Remaining,
                  Room,
                  Status);
            end if;

         when Distance_Header                        =>
            Dist_Code := 0;
            Dist := State.Ring (State.Ring_Last);
            if not State.Implicit then
               Next_Symbol_Of
                 (Input, Position, State.Blocks (Distance), Status);
               if Status = OK then
                  Tree_Id :=
                    State.Work.Distance_Map
                      (State.Blocks (Distance).Last
                       * 4
                       + (if State.Copy_Len >= 5
                          then 3
                          else State.Copy_Len - 2));
                  Read_Symbol
                    (Input,
                     Position,
                     State.Work.Distance_Trees (Tree_Id),
                     Distance_Alphabet (State.NPostfix, State.NDirect),
                     Dist_Code,
                     Status);
               end if;
               if Status = OK then
                  Decode_Distance
                    (Input,
                     Position,
                     Dist_Code,
                     State.NPostfix,
                     State.NDirect,
                     State.Ring,
                     State.Ring_Last,
                     Dist,
                     Status);
               end if;
            end if;
            if Status = OK then
               Max_Dist := Natural'Min (State.Pos, State.Window);
               if Dist > Max_Dist then
                  if State.Copy_Len not in Dictionary.Word_Length then
                     Status := Invalid_Dictionary_Reference;
                  else
                     Dictionary.Transform_Word
                       (State.Copy_Len,
                        Dist - Max_Dist - 1,
                        State.Word,
                        State.Word_Last,
                        Word_Valid);
                     if not Word_Valid then
                        Status := Invalid_Dictionary_Reference;
                     elsif State.Word_Last > State.Remaining then
                        Status := Invalid_Command_Length;
                     else
                        State.Word_Pos := 0;
                        State.Step := Dictionary_Copy;
                     end if;
                  end if;
               elsif State.Copy_Len > State.Remaining then
                  Status := Invalid_Command_Length;
               else
                  State.Dist := Dist;
                  if Dist_Code /= 0 then
                     State.Ring_Last := (State.Ring_Last + 1) mod 4;
                     State.Ring (State.Ring_Last) := Dist;
                  end if;
                  State.Step := Back_Copy;
               end if;
            end if;

         when Back_Copy | Dictionary_Copy | Raw_Copy =>
            Count :=
              (case State.Step is
                 when Back_Copy       => State.Copy_Len,
                 when Dictionary_Copy => State.Word_Last - State.Word_Pos,
                 when others          => State.Remaining);
            Count := Natural'Min (Count, Room);
            if Count = 0 then
               Status := Need_Output;
            elsif State.Step = Back_Copy then
               Copy_Back
                 (Byte_Array (State.History), State.Pos, State.Dist, Count);
               State.Copy_Len := State.Copy_Len - Count;
            elsif State.Step = Dictionary_Copy then
               State.History (State.Pos + 1 .. State.Pos + Count) :=
                 History_Array
                   (State.Word (State.Word_Pos + 1 .. State.Word_Pos + Count));
               State.Pos := State.Pos + Count;
               State.Word_Pos := State.Word_Pos + Count;
            else
               Count := Natural'Min (Count, Bytes_Left (Input, Position));
               if Count = 0 then
                  Status := Truncated_Input;
               else
                  State.History (State.Pos + 1 .. State.Pos + Count) :=
                    History_Array
                      (Input
                         (Input'First
                          + Position / 8
                          .. Input'First + Position / 8 + Count - 1));
                  State.Pos := State.Pos + Count;
                  Position := Position + 8 * Count;
               end if;
            end if;
            if Status = OK then
               State.Remaining := State.Remaining - Count;
               if (State.Step = Back_Copy and then State.Copy_Len = 0)
                 or else (State.Step = Dictionary_Copy
                          and then State.Word_Pos = State.Word_Last)
               then
                  State.Step := Command_Header;
               end if;
            end if;

         when Skip_Metadata                          =>
            Count :=
              Natural'Min (State.Remaining, Bytes_Left (Input, Position));
            Position := Position + 8 * Count;
            State.Remaining := State.Remaining - Count;
            if State.Remaining > 0 then
               Status := Truncated_Input;
            end if;

         when Final_Padding                          =>
            Skip_Padding (Input, Position, Status);
            if Status = OK then
               State.Step := Finished;
            end if;

         when Finished | Failed                      =>
            null;
      end case;

      if Status = Truncated_Input then
         --  Raw bytes and metadata are independently committed; all other
         --  readers are transactions, possibly stopping partway through a
         --  field or a switch. Leave their input available for the retry.
         if State.Step not in Raw_Copy | Skip_Metadata | Literals then
            Position := Saved_Bit;
            if State.Step in Command_Header | Distance_Header then
               State.Blocks (Saved_Category).Last := Saved.Last;
               State.Blocks (Saved_Category).Second := Saved.Second;
               State.Blocks (Saved_Category).Count := Saved.Count;
            end if;
         end if;
         Status := Need_Input;
      end if;

      Count := State.Pos - Start_Pos;
      State.Bit_Offset := Position mod 8;
      if Status /= OK then
         return;
      end if;
      if State.Step = Dictionary_Copy and then State.Word_Last = 0 then
         State.Step := Command_Header;
         if Position = Saved_Bit then
            if State.Stalled = Max_Stalled_Commands then
               Status := No_Progress;
               return;
            end if;
            State.Stalled := State.Stalled + 1;
         else
            State.Stalled := 0;
         end if;
      elsif Count > 0 or else Position > Saved_Bit then
         State.Stalled := 0;
      end if;
      if State.Remaining = 0
        and then State.Step
                 in Command_Header
                  | Literals
                  | Distance_Header
                  | Raw_Copy
                  | Skip_Metadata
      then
         State.Step := (if State.Is_Last then Final_Padding else Meta_Header);
      end if;
   end Advance;
begin
   Consumed := 0;
   Produced := 0;
   Status := OK;
   if State.Step = Failed then
      Status := State.Error;
      return;
   elsif State.Step = Finished then
      return;
   elsif Input'Length > Natural'Last / 8 then
      Status := Input_Too_Large;
      State.Step := Failed;
      State.Error := Status;
      return;
   end if;

   loop
      pragma Loop_Invariant (Valid_State (State));
      pragma Loop_Invariant (Produced <= Output'Length);
      pragma Loop_Invariant (Flushed <= Produced);
      pragma Loop_Invariant (Flush_Start <= State.Pos);
      pragma Loop_Invariant (Produced - Flushed = State.Pos - Flush_Start);
      pragma Loop_Invariant (Position mod 8 = State.Bit_Offset);
      pragma Loop_Invariant (State.Step not in Finished | Failed);
      pragma
        Loop_Variant
          (Increases => Position,
           Decreases => State.Remaining,
           Increases => State.Stalled,
           Increases => Phase'Pos (State.Step));
      if State.Pos = History_Size then
         if Produced > Flushed then
            Output (Output'First + Flushed .. Output'First + Produced - 1) :=
              Byte_Array (State.History (Flush_Start + 1 .. State.Pos));
            Flushed := Produced;
         end if;
         State.History (1 .. State.Window) :=
           State.History (State.Pos - State.Window + 1 .. State.Pos);
         State.Pos := State.Window;
         Flush_Start := State.Pos;
      end if;
      Start_Pos := State.Pos;
      Room := Natural'Min (Output'Length - Produced, History_Size - State.Pos);
      Advance (State, Input, Position, Room, Status);
      Produced := Produced + (State.Pos - Start_Pos);
      exit when Status /= OK or else State.Step = Finished;
   end loop;

   if Produced > Flushed then
      Output (Output'First + Flushed .. Output'First + Produced - 1) :=
        Byte_Array (State.History (Flush_Start + 1 .. State.Pos));
   end if;
   Consumed := Natural'Min (Position / 8, Input'Length);
   State.Bit_Offset := Position mod 8;
   if Status not in OK | Need_Input | Need_Output then
      State.Error := Status;
      State.Step := Failed;
   end if;
end Process;
