with Ion; use Ion;
with Ion.Builders;

package System_Records
  with SPARK_Mode
is
   type Mode is
     (Environment_Text, Environment_Raw, Process_Basic, Process_Args);
   function Is_Environment (M : Mode) return Boolean
   is (M in Environment_Text | Environment_Raw);
   function Command_Name (M : Mode) return String
   is (if Is_Environment (M) then "ion-env" else "ion-proc");
   function Record_Name (M : Mode) return String;
   Max_Arguments : constant := 2_048;
   type Process_Info is record
      PID,
      PPID,
      Threads,
      User_Ticks,
      System_Ticks,
      Start_Ticks,
      Virtual_Bytes,
      Resident_Pages          : Word := 0;
      Name_First, Name_Length : Natural := 0;
      State                   : Character := 'R';
   end record;
   function Fits (Item : Process_Info; Length : Natural) return Boolean
   is (Item.Name_First <= Length
       and then Item.Name_Length <= Length - Item.Name_First);
   procedure Unsigned
     (Data : String; Value : out Word; Status : out Status_Type)
   with Global => null, Always_Terminates;
   procedure Parse_Stat
     (Data : String; Item : out Process_Info; Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Data'Last < Positive'Last,
     Post   => Fits (Item, Data'Length);
   procedure Encode_Environment
     (Name, Value : String;
      Raw         : Boolean;
      Buffer      : in out String;
      P           : in out Builders.State;
      Status      : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Encode_Process
     (Data                     : String;
      Item                     : Process_Info;
      Page_Size                : Word;
      UID_Known                : Boolean;
      UID                      : Word;
      Include_Args, Args_Known : Boolean;
      Args                     : String;
      Buffer                   : in out String;
      P                        : in out Builders.State;
      Status                   : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last
       and then Fits (Item, Data'Length)
       and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Describe
     (M      : Mode;
      Buffer : in out String;
      P      : in out Builders.State;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
end System_Records;
