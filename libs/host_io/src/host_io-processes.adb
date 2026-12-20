with Host_IO.Linux;

package body Host_IO.Processes
  with SPARK_Mode
is
   procedure Append (V : in out Vector; Value : String; Result : out Status) is
   begin
      if (for some C of Value => C = ASCII.NUL) then
         Result := Invalid_Name;
      elsif Value'Length >= V.Capacity - V.Last then
         Result := No_Space;
      else
         V.Data (V.Last + 1 .. V.Last + Value'Length) := Value;
         V.Last := V.Last + Value'Length + 1;
         V.Data (V.Last) := ASCII.NUL;
         Result := Ok;
      end if;
   end Append;

   procedure Raw_Spawn
     (Program                              : String;
      PL                                   : Integer;
      Args                                 : String;
      AL                                   : Integer;
      Env                                  : String;
      EL                                   : Integer;
      Directory                            : String;
      DL, Input, Output, Errors, New_Group : Integer;
      PID, Error                           : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_spawn",
     Always_Terminates => False,
     Global            =>
       (Input => Process.Context, In_Out => Byte_IO.Streams),
     Pre               =>
       Valid_Name (Program)
       and then PL = Program'Length
       and then AL in 0 .. Args'Length
       and then EL in -1 .. Env'Length
       and then DL = Directory'Length
       and then (DL = 0 or else Valid_Name (Directory)),
     Post              => (if Error = 0 then PID > 1 else PID = 0);

   procedure Spawn
     (P                     : in out Child;
      Program               : String;
      Args                  : Vector;
      Input, Output, Errors : Pipe_End;
      Result                : out Status;
      Directory             : String := "";
      Environment           : Vector := Inherited;
      New_Group             : Boolean := False)
   is
      PID, Error : Integer;
   begin
      if not Valid_Name (Program)
        or else (Directory /= "" and then not Valid_Name (Directory))
      then
         Result := Invalid_Name;
         return;
      end if;
      Raw_Spawn
        (Program,
         Program'Length,
         Args.Data,
         Args.Last,
         Environment.Data,
         (if Environment.Capacity = 0 then -1 else Environment.Last),
         Directory,
         Directory'Length,
         Number (Input),
         Number (Output),
         Number (Errors),
         Boolean'Pos (New_Group),
         PID,
         Error);
      PIDs.Bind (P.PID, PID);
      P.Group := New_Group;
      Result :=
        (case Error is
           when 22     => Invalid_Name,
           when 7      => Limit_Exceeded,
           when others => Linux.Decode (Error));
   end Spawn;

   procedure Spawn
     (P           : in out Child;
      Program     : String;
      Args        : Vector;
      Result      : out Status;
      Directory   : String := "";
      Environment : Vector := Inherited;
      New_Group   : Boolean := False)
   is
      Empty : Pipe_End;
   begin
      Spawn
        (P,
         Program,
         Args,
         Empty,
         Empty,
         Empty,
         Result,
         Directory,
         Environment,
         New_Group);
   end Spawn;

   procedure Raw_Wait (PID, Blocking : Integer; State, Code : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_wait",
     Always_Terminates => False,
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => PID > 0 and then Blocking in 0 .. 1,
     Post              =>
       State in 0 .. 3
       and then (if Blocking = 1 then State /= 0)
       and then (case State is
                   when 1      => Code in 0 .. 255,
                   when 2      => Code > 0,
                   when others => Code = 0);

   procedure Wait
     (P : in out Child; Finish : out Outcome; Blocking : Boolean := True)
   is
      State, Code : Integer;
   begin
      Raw_Wait (PIDs.Value (P.PID), Boolean'Pos (Blocking), State, Code);
      Finish := (Child_State'Val (State), Code);
      if Finish.State /= Running then
         PIDs.Invalidate (P.PID);
      end if;
   end Wait;

   procedure Raw_Kill (PID, Group : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_kill",
     Always_Terminates => False,
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => PID > 0;
   procedure Kill (P : Child; Result : out Status) is
      Error : Integer;
   begin
      Raw_Kill (PIDs.Value (P.PID), Boolean'Pos (P.Group), Error);
      Result := Linux.Decode (Error);
   end Kill;
end Host_IO.Processes;
