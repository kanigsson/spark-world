with Interfaces; use Interfaces;

--  One invocation, one client and at most one command. The three state
--  queries describe the resources owned by the C bindings. In particular,
--  observing exit does not reap the leader or free its process group ID.

package Native
  with
    SPARK_Mode,
    Abstract_State => (Arguments, Client, Pool, Status, Child, Options)
is
   type Pool_State is (Closed, Searching, Locked) with Convention => C;
   type Process_State is (Idle, Active, Stop_Requested) with Convention => C;
   type Attempt is (Busy, Acquired, Failed) with Convention => C;

   --  Poll reports what the OS observed. A quota code may be an ordinary
   --  exit. A pending wait may include a Windows CPU sample.
   type Wait_Kind is
     (Pending,
      Poll_Error,
      Exit_Status,
      Quota_Status,
      Signal_Status,
      XCPU_Status)
   with Convention => C;
   type Observation is record
      Kind   : Wait_Kind;
      Code   : Unsigned_32;
      Sample : Long_Float;
   end record
   with Convention => C;

   --  Reaping can uncover a launch failure even after observing exit.
   type Reap_State is (Collected, Launch_Failed, Reap_Failed)
   with Convention => C;
   type Cleanup is record
      State : Reap_State;
      CPU   : Long_Float;
   end record
   with Convention => C;

   type Reason is
     (Runner_Error,
      Exited,
      Signaled,
      CPU_Limit,
      Wall_Limit,
      Cancelled_Run,
      Parent_Lost)
   with Convention => C;
   type Answer is record
      Cause : Reason;
      Code  : Unsigned_32;
      CPU   : Long_Float;
   end record
   with Convention => C;

   function Permit return Pool_State
   with
     Import,
     Convention    => C,
     External_Name => "runner_permit",
     Global        => Pool;
   function Status_Open return Integer
   with
     Import,
     Convention    => C,
     External_Name => "runner_writing",
     Global        => Status;
   function Writing return Boolean
   is (Status_Open /= 0);
   function Life return Process_State
   with
     Import,
     Convention    => C,
     External_Name => "runner_life",
     Global        => Child;

   procedure Initialize (Count : out Integer; Wide : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_init",
     Global            =>
       (Output => (Arguments, Client, Pool, Status, Child, Options)),
     Post              =>
       Count = Arg_Count and Permit = Closed and not Writing and Life = Idle;

   function Arg_Count return Integer
   with
     Import,
     Convention    => C,
     External_Name => "runner_arg_count",
     Global        => Arguments;

   function Length (Arg : Positive) return Natural
   with
     Import,
     Convention    => C,
     External_Name => "runner_length",
     Global        => Arguments,
     Pre           => Arg <= Arg_Count;

   function Element (Arg, Pos : Positive) return Unsigned_16
   with
     Import,
     Convention    => C,
     External_Name => "runner_element",
     Global        => Arguments,
     Pre           => Arg <= Arg_Count and then Pos <= Length (Arg);

   type Paths is record
      Pool_File, Report, Cancel, Input, Output, Command : Natural;
   end record
   with Convention => C;

   --  A path is either omitted (zero) or refers to a consumed option.
   function Paths_Before (Files : Paths; Pos : Positive) return Boolean
   is (Files.Pool_File < Pos
       and Files.Report < Pos
       and Files.Cancel < Pos
       and Files.Input < Pos
       and Files.Output < Pos);

   function Has_Pool return Integer
   with
     Import,
     Convention    => C,
     External_Name => "runner_has_pool",
     Global        => Options;
   procedure Configure (Files : Paths)
   with
     Import,
     Convention        => C,
     Always_Terminates => True,
     External_Name     => "runner_configure",
     Global            => (Input => Arguments, Output => Options),
     Pre               =>
       Files.Command in 1 .. Arg_Count
       and then Paths_Before (Files, Files.Command),
     Post              => (Has_Pool /= 0) = (Files.Pool_File /= 0);

   procedure Help (Error : Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_help",
     Global            => null;

   procedure Watch (PID : Unsigned_32; OK : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_watch",
     Global            => (Output => Client);

   type Client_State is (Alive, Cancelled, Lost) with Convention => C;
   procedure Check_Client (State : out Client_State)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_check",
     Global            => (Input => (Client, Arguments, Options));

   procedure Open_Pool (First, Slots : out Unsigned_32; OK : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_open_pool",
     Global            => (Input => (Arguments, Options), In_Out => Pool),
     Pre               => Has_Pool /= 0 and Permit = Closed,
     Post              =>
       Permit = (if OK /= 0 then Searching else Closed)
       and (if OK /= 0 then Slots > 0);

   procedure Try_Lock (Slot : Unsigned_32; Result : out Attempt)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_try_lock",
     Global            => (In_Out => Pool),
     Pre               => Permit = Searching,
     Post              =>
       Permit = (if Result = Acquired then Locked else Searching);

   procedure Pause (Ms : Natural)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_pause",
     Global            => (Input => Client);

   procedure Release_Pool
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_release",
     Global            => (Input => (Child, Status), In_Out => Pool),
     Pre               => Life = Idle and not Writing,
     Post              => Permit = Closed;

   procedure Open_Status (OK : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_open_status",
     Global            => (Input => (Arguments, Options), In_Out => Status),
     Pre               => not Writing,
     Post              => Writing = (OK /= 0);

   type Code_Units is array (Positive range <>) of Unsigned_16
   with Convention => C;
   subtype Command_Line is Code_Units (1 .. 32_767);

   procedure Launch
     (Command : Command_Line;
      CPU     : Unsigned_32;
      Bytes   : Unsigned_64;
      OK      : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_launch",
     Global            =>
       (Input => (Arguments, Options, Pool, Status, Client), In_Out => Child),
     Pre               =>
       Writing
       and then Life = Idle
       and then (if Has_Pool /= 0 then Permit = Locked)
       and then Command (Command'Last) = 0,
     Post              => Life = (if OK /= 0 then Active else Idle);

   procedure Started
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_started",
     Global            => (Input => Child, In_Out => Status),
     Pre               => Writing and Life = Active,
     Post              => Writing;

   function Elapsed return Unsigned_64
   with
     Import,
     Convention    => C,
     External_Name => "runner_elapsed",
     Volatile_Function,
     Global        => Child,
     Pre           => Life = Active;

   procedure Poll (Ms : Natural; Seen : out Observation)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_poll",
     Global            => (Input => (Client, Child)),
     Pre               => Life = Active;

   procedure Stop
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_stop",
     Global            => (In_Out => Child),
     Pre               => Life = Active,
     Post              => Life = Stop_Requested;

   procedure Reap (Final : out Cleanup)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_reap",
     Global            => (In_Out => Child),
     Pre               => Life = Stop_Requested,
     Post              => Life = Idle;

   procedure Finish (Result : Answer; OK : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "runner_finish",
     Global            => (Input => Child, In_Out => Status),
     Pre               => Writing and Life = Idle,
     Post              => not Writing;

end Native;
