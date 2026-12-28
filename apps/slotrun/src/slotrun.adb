with Ada.Command_Line;
with Interfaces; use Interfaces;
with Native;     use Native;

with Policy;

procedure Slotrun
with
  SPARK_Mode,
  Always_Terminates => False,
  Post              => Permit = Closed and Life = Idle and not Writing
is
   Count, Wide, OK        : Integer;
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

   --  All protocol numbers are unsigned decimal. Do not let an invalid
   --  or overflowing limit turn into zero (unlimited).
   procedure Parse
     (Arg : Positive; Value : out Unsigned_32; Valid : out Boolean)
   with Pre => Arg <= Arg_Count
   is
      Acc   : Long_Long_Integer := 0;
      Digit : Long_Long_Integer;
   begin
      Valid := False;
      Value := 0;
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
   end Parse;

   procedure Parse_Options (Good : out Boolean)
   with
     Pre  => Count = Arg_Count and Count > 0 and Files = (others => 0),
     Post =>
       (if Good
        then
          Files.Command in 1 .. Count
          and Files.Pool_File < Files.Command
          and Files.Report < Files.Command
          and Files.Cancel < Files.Command
          and Files.Input < Files.Command
          and Files.Output < Files.Command)
   is
      I     : Positive := 1;
      Valid : Boolean;
      type Option is
        (Pool_Path,
         Report,
         Cancel,
         Input,
         Output,
         Parent,
         Time,
         Space,
         Deadline);
      Seen  : array (Option) of Boolean := (others => False);
      Key   : Option;
   begin
      Good := False;
      while I < Count loop
         pragma
           Loop_Invariant
             (Files.Pool_File < I
                and Files.Report < I
                and Files.Cancel < I
                and Files.Input < I
                and Files.Output < I);
         pragma Loop_Variant (Increases => I);
         if Length (I + 1) = 0 then
            return;
         elsif Matches (I, "--") then
            Files.Command := I + 1;
            Good := True;
            return;
         elsif Matches (I, "--pool") then
            Key := Pool_Path;
         elsif Matches (I, "--status") then
            Key := Report;
         elsif Matches (I, "--cancel") then
            Key := Cancel;
         elsif Matches (I, "--input") then
            Key := Input;
         elsif Matches (I, "--output") then
            Key := Output;
         elsif Matches (I, "--parent") then
            Key := Parent;
         elsif Matches (I, "--cpu") then
            Key := Time;
         elsif Matches (I, "--memory") then
            Key := Space;
         elsif Matches (I, "--wall") then
            Key := Deadline;
         else
            return;
         end if;
         if Seen (Key) or I + 1 = Count then
            return;
         end if;
         Seen (Key) := True;
         Valid := True;
         case Key is
            when Pool_Path =>
               Files.Pool_File := I + 1;

            when Report    =>
               Files.Report := I + 1;

            when Cancel    =>
               Files.Cancel := I + 1;

            when Input     =>
               Files.Input := I + 1;

            when Output    =>
               Files.Output := I + 1;

            when Parent    =>
               Parse (I + 1, PID, Valid);
               if PID = 0 then
                  return;
               end if;

            when Time      =>
               Parse (I + 1, CPU, Valid);

            when Space     =>
               Parse (I + 1, Memory, Valid);

            when Deadline  =>
               Parse (I + 1, Wall, Valid);
         end case;
         if not Valid then
            return;
         end if;
         I := I + 2;
      end loop;
   end Parse_Options;

   --  Copy UTF-16 units verbatim, doubling backslashes before a quote
   --  or the closing delimiter. Reserve the last unit for the NUL.
   procedure Encode (Valid : out Boolean)
   with
     Pre  => Count = Arg_Count and Files.Command in 1 .. Count,
     Post => Command (Command'Last) = 0
   is
      Quoted  : Boolean;
      Quote   : constant := 34;
      Slash   : constant := 92;
      Last    : Natural := 0;
      Slashes : Natural;
      C       : Unsigned_16;

      --  Emit a run of backslashes and the following code unit. Before
      --  a quote, the low bit distinguishes a literal from a delimiter.
      procedure Append
        (Ch : Unsigned_16; Run : Natural := 0; Delimiter : Boolean := False)
      with
        Pre  =>
          Last < Command'Last
          and Run < Command'Last
          and Ch /= Slash
          and (if Delimiter then Ch = Quote)
          and Command (Command'Last) = 0,
        Post =>
          Last < Command'Last
          and then Command (Command'Last) = 0
          and then (if Valid
                    then
                      Last > Last'Old
                      and then Command (Last) = Ch
                      and then Command (1 .. Last'Old)
                               = Command'Old (1 .. Last'Old)
                      and then (for all I in Last'Old + 1 .. Last - 1 =>
                                  Command (I) = Slash)
                      and then (if Ch /= Quote
                                then Last - Last'Old - 1 = Run
                                else
                                  (Last - Last'Old - 1) / 2 = Run
                                  and ((Last - Last'Old - 1) mod 2 = 0)
                                      = Delimiter))
      is
         Copies : constant Natural :=
           (if Ch /= Quote
            then Run
            elsif Delimiter
            then 2 * Run
            else 2 * Run + 1);
      begin
         Valid := Last + Copies + 1 < Command'Last;
         if Valid then
            Command (Last + 1 .. Last + Copies) := (others => Slash);
            Last := Last + Copies + 1;
            Command (Last) := Ch;
         end if;
      end Append;
   begin
      Command (Command'Last) := 0;
      for Arg in Files.Command .. Count loop
         pragma
           Loop_Invariant (Last < Command'Last and Command (Command'Last) = 0);
         if Arg > Files.Command then
            Append (32);
            if not Valid then
               return;
            end if;
         end if;
         --  Some programs (including cmd.exe) handle quotes around
         --  ordinary words literally. Leave simple arguments untouched.
         Quoted :=
           Length (Arg) = 0
           or else (for some I in 1 .. Length (Arg) =>
                      Element (Arg, I) in 0 .. 32 | Quote | Slash);
         if Quoted then
            Append (Quote, Delimiter => True);
            if not Valid then
               return;
            end if;
         end if;
         Slashes := 0;
         for Pos in 1 .. Length (Arg) loop
            pragma
              Loop_Invariant
                (Slashes < Command'Last
                   and Last < Command'Last
                   and Command (Command'Last) = 0);
            C := Element (Arg, Pos);
            if C = Slash then
               if Slashes = Command'Last - 1 then
                  Valid := False;
                  return;
               end if;
               Slashes := Slashes + 1;
            else
               Append (C, Slashes);
               if not Valid then
                  return;
               end if;
               Slashes := 0;
            end if;
         end loop;
         if Quoted then
            Append (Quote, Slashes, Delimiter => True);
            if not Valid then
               return;
            end if;
         end if;
      end loop;
      Command (Last + 1) := 0;
      Valid := True;
   end Encode;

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
         Pause (Backoff);
         Backoff := Integer'Min (50, 2 * Backoff);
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
      Limit         : constant Unsigned_64 := Unsigned_64 (Wall) * 1000;
      Cap           : constant Positive :=
        (if Files.Cancel /= 0 then 20 else Integer'Last);
      Spawned, Done : Integer;
      Condition     : Client_State;
      Used          : Unsigned_64;
      Budget        : Natural;
      Cause         : Reason := Runner_Error;
   begin
      Check_Client (Condition);
      if Condition /= Alive then
         Result.Cause := Policy.Cancellation (Condition);
         return;
      end if;
      Launch (Command, CPU, Unsigned_64 (Memory) * 2**20, Spawned);
      if Spawned = 0 then
         return;
      end if;
      Started;
      loop
         Used := Elapsed;
         Budget := Policy.Wait_Ms (Limit, Used, Cap);
         Poll (Budget, Done, Result);
         exit when Done /= 0;
         Check_Client (Condition);
         if Condition /= Alive then
            Cause := Policy.Cancellation (Condition);
            exit;
         elsif Budget = 0 then
            Cause := Wall_Limit;
            exit;
         end if;
      end loop;
      Stop;
      Reap (Result);
      if Cause /= Runner_Error then
         Result.Cause := Cause;
         Result.Code := 0;
      end if;
   end Supervise;

   Valid, Admitted : Boolean;
begin
   Initialize (Count, Wide);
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
   if Valid and Wide /= 0 then
      Encode (Valid);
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
