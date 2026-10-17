package Ion.Symbols
  with SPARK_Mode
is
   subtype Slot_Count is Natural range 0 .. Max_Symbols;
   subtype Text_Position is Natural range 0 .. Max_Symbol_Bytes;
   type Slot is record
      First  : Text_Position := 0;
      Length : Text_Position := 0;
      Known  : Boolean := False;
   end record;
   type Slot_Array is array (1 .. Max_Symbols) of Slot;
   type Table is record
      Text  : String (1 .. Max_Symbol_Bytes) := [others => ' '];
      Used  : Text_Position := 0;
      Count : Slot_Count := 0;
      Slots : Slot_Array := [others => <>];
   end record;
   function Valid (T : Table) return Boolean
   is (for all J in 1 .. T.Count =>
         T.Slots (J).First <= T.Used
         and then T.Slots (J).Length <= T.Used - T.Slots (J).First);
   function System_Text (SID : Natural) return String;
   function Exists (T : Table; SID : Symbol_ID) return Boolean
   is (SID <= 9 + T.Count);
   function Known (T : Table; SID : Symbol_ID) return Boolean
   is (if SID in 1 .. 9
       then True
       elsif SID >= 10 and then SID - 9 <= T.Count
       then T.Slots (SID - 9).Known
       else False);
   function Text (T : Table; SID : Symbol_ID) return String
   with Pre => Valid (T) and Exists (T, SID);
   procedure Add
     (T      : in out Table;
      Value  : String;
      Known  : Boolean;
      Status : in out Status_Type)
   with Global => null, Always_Terminates, Pre => Valid (T), Post => Valid (T);
   procedure Reset (T : out Table)
   with Global => null, Always_Terminates, Post => Valid (T) and T.Count = 0;
   --  Intern chooses the first known SID, including system symbols.
   procedure Intern
     (T      : in out Table;
      Value  : String;
      SID    : out Symbol_ID;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Valid (T),
     Post   => Valid (T) and Exists (T, SID);
   --  A self-contained local symbol table, ready to precede user values.
   procedure Write_Table
     (T      : Table;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Valid (T) and Used <= Buffer'Length,
     Post   => Used <= Buffer'Length;
end Ion.Symbols;
