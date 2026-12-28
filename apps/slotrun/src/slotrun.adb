with Ada.Command_Line;
with Interfaces; use Interfaces;
with Native;     use Native;
with Encode_Windows_Command;
with Policy;
with Collect;

procedure Slotrun
with
  SPARK_Mode,
  Always_Terminates => False,
  Post              => Permit = Closed and Life = Idle and not Writing
is
   Count, OK              : Integer;
   Host                   : Platform;
   PID, CPU, Wall, Memory : Unsigned_32 := 0;
   Files                  : Paths := (others => 0);
   Command                : Command_Line := (others => 0);
   Result                 : Answer := (Runner_Error, 0, 0.0);

   function Matches (Arg : Positive; Name : String) return Boolean
   with Pre => Arg <= Arg_Count and Name'First = 1
   is
   begin
      if Length (Arg) /= Name'Length then
         return False;
      end if;
      for I in Name'Range loop
         if Element (Arg, I) /= Character'Pos (Name (I)) then
            return False;
         end if;
      end loop;
      return True;
   end Matches;

   --  Zero is a valid limit, so remember its presence separately.
   procedure Number
     (Arg   : Positive;
      Value : out Unsigned_32;
      Seen  : in out Boolean;
      Valid : out Boolean)
   with Pre => Arg <= Arg_Count
   is
      Acc   : Long_Long_Integer := 0;
      Digit : Long_Long_Integer;
   begin
      Valid := False;
      Value := 0;
      if Seen then
         return;
      end if;
      Seen := True;
      for I in 1 .. Length (Arg) loop
         pragma Loop_Invariant (Acc in 0 .. 2**32 - 1);
         Digit := Long_Long_Integer (Element (Arg, I));
         if Digit not in 48 .. 57 then
            return;
         end if;
         Acc := Acc * 10 + (Digit - 48);
         if Acc > 2**32 - 1 then
            return;
         end if;
      end loop;
      Value := Unsigned_32 (Acc);
      Valid := Length (Arg) > 0;
   end Number;

   procedure Parse_Options (Good : out Boolean)
   with
     Pre  => Count = Arg_Count and Count > 0 and Files = (others => 0),
     Post =>
       (if Good
        then
          Files.Command in 1 .. Count
          and then Paths_Before (Files, Files.Command))
   is
      I                                          : Positive := 1;
      Valid                                      : Boolean;
      Have_PID, Have_CPU, Have_Memory, Have_Wall : Boolean := False;

      procedure Path (Index : in out Natural)
      with Pre => I < Count, Post => Index = I + 1 and Valid = (Index'Old = 0)
      is
      begin
         Valid := Index = 0;
         Index := I + 1;
      end Path;
   begin
      Good := False;
      while I < Count loop
         pragma Loop_Invariant (Paths_Before (Files, I));
         pragma Loop_Variant (Increases => I);
         if Length (I + 1) = 0 then
            return;
         elsif Matches (I, "--") then
            Files.Command := I + 1;
            Good := True;
            return;
         elsif I + 1 = Count then
            return;
         elsif Matches (I, "--pool") then
            Path (Files.Pool_File);
         elsif Matches (I, "--status") then
            Path (Files.Report);
         elsif Matches (I, "--cancel") then
            Path (Files.Cancel);
         elsif Matches (I, "--input") then
            Path (Files.Input);
         elsif Matches (I, "--output") then
            Path (Files.Output);
         elsif Matches (I, "--parent") then
            Number (I + 1, PID, Have_PID, Valid);
            if PID = 0 then
               return;
            end if;
         elsif Matches (I, "--cpu") then
            Number (I + 1, CPU, Have_CPU, Valid);
         elsif Matches (I, "--memory") then
            Number (I + 1, Memory, Have_Memory, Valid);
         elsif Matches (I, "--wall") then
            Number (I + 1, Wall, Have_Wall, Valid);
         else
            return;
         end if;
         if not Valid then
            return;
         end if;
         I := I + 2;
      end loop;
   end Parse_Options;

   --  Local requests need no pool. Otherwise leave the file open for
   --  Release_Pool on every path, including cancellation while waiting.
   procedure Acquire (Admitted : out Boolean)
   with
     Pre               => Permit = Closed,
     Post              =>
       (if Admitted and then Has_Pool /= 0 then Permit = Locked),
     Always_Terminates => False
   is
      Backoff            : Positive range 1 .. 50 := 1;
      First, Slot, Slots : Unsigned_32;
      State              : Attempt;
      Opened             : Integer;
      Condition          : Client_State;
   begin
      Admitted := False;
      if Has_Pool = 0 then
         Admitted := True;
         return;
      end if;
      Open_Pool (First, Slots, Opened);
      if Opened = 0 then
         return;
      end if;
      First := First mod Slots;
      loop
         pragma Loop_Invariant (Permit = Searching and First < Slots);
         Check_Client (Condition);
         if Condition /= Alive then
            Result.Cause := Policy.Cancellation (Condition);
            return;
         end if;
         Slot := First;
         for I in 1 .. Slots loop
            pragma Loop_Invariant (Permit = Searching and Slot < Slots);
            --  Exactly the circular scan starting at First, even when
            --  First + I - 1 would overflow a 32-bit unsigned sum.
            pragma
              Loop_Invariant
                (Slot
                   = (if I - 1 < Slots - First
                      then First + (I - 1)
                      else I - 1 - (Slots - First)));
            --  A large full pool must remain interruptible during a scan.
            if I mod 1024 = 0 then
               Pause (0);
               Check_Client (Condition);
               if Condition /= Alive then
                  Result.Cause := Policy.Cancellation (Condition);
                  return;
               end if;
            end if;
            Try_Lock (Slot, State);
            case State is
               when Acquired =>
                  Admitted := True;
                  return;

               when Failed   =>
                  return;

               when Busy     =>
                  Slot := (if Slot = Slots - 1 then 0 else Slot + 1);
            end case;
         end loop;
         --  Grow gradually so a burst of short commands does not leave
         --  newly freed slots idle for most of the next retry interval.
         Pause (Backoff);
         Backoff := Integer'Min (50, Backoff + 1);
      end loop;
   end Acquire;

   --  A supervisory decision takes precedence over the signal used
   --  to implement it. Reaping still supplies the measured CPU time.
   procedure Supervise
   with
     Pre               =>
       Life = Idle
       and then Writing
       and then (if Has_Pool /= 0 then Permit = Locked)
       and then Command (Command'Last) = 0,
     Post              => Life = Idle and Writing,
     Always_Terminates => False
   is
      Wall_Ms   : constant Unsigned_64 := Unsigned_64 (Wall) * 1000;
      Cap       : constant Positive :=
        (if Files.Cancel /= 0 then 20 else Integer'Last);
      Spawned   : Launch_Result;
      Seen      : Observation;
      Final     : Cleanup;
      Condition : Client_State;
      Used      : Unsigned_64;
      Budget    : Natural;
   begin
      Check_Client (Condition);
      if Condition /= Alive then
         Result.Cause := Policy.Cancellation (Condition);
         return;
      end if;
      Launch (Command, CPU, Unsigned_64 (Memory) * 2**20, Spawned);
      if Spawned = No_Child then
         return;
      end if;
      Started;
      if Spawned = Abort_Launch then
         Collect (Host, Final);
         Result := (Runner_Error, 0, Final.CPU);
         return;
      end if;
      loop
         Used := Elapsed;
         Budget := Policy.Wait_Ms (Wall_Ms, Used, Cap);
         Poll (Budget, Seen);
         exit when Policy.Poll_Complete (Seen, CPU);
         Check_Client (Condition);
         exit when Condition /= Alive or Budget = 0;
      end loop;
      Collect (Host, Final);
      Result := Policy.Classify (Seen, Final, CPU, Condition, Budget = 0);
   end Supervise;

   Valid, Admitted : Boolean;
begin
   Initialize (Count, Host);
   Ada.Command_Line.Set_Exit_Status (125);
   if Count = 1 and then Matches (1, "--help") then
      Help (0);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Success);
      return;
   end if;
   if Count <= 0 then
      Help (1);
      return;
   end if;
   Parse_Options (Valid);
   if Valid and Host = Windows then
      Encode_Windows_Command (Files.Command, Command, Valid);
   end if;
   if not Valid then
      Help (1);
      return;
   end if;
   Configure (Files);
   Open_Status (OK);
   if OK = 0 then
      return;
   end if;
   Watch (PID, OK);
   if OK /= 0 then
      Acquire (Admitted);
      if Admitted then
         Supervise;
      end if;
   end if;
   Finish (Result, OK);
   Release_Pool;
   if OK /= 0 then
      Ada.Command_Line.Set_Exit_Status
        (Ada.Command_Line.Exit_Status (Policy.Exit_Code (Result)));
   end if;
end Slotrun;
