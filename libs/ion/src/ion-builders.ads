with Ion.Symbols;
with Ion.Binary;

--  Convenience writer over a caller's buffer. Fields and symbol values are
--  interned automatically. Emit Write_Table before values using new symbols.

package Ion.Builders
  with SPARK_Mode
is
   type Frame is record
      First            : Natural := 0;
      Value_Kind       : Container_Kind := List_Kind;
      Annotations      : Annotation_Array := [others => 0];
      Annotation_Count : Natural range 0 .. Max_Annotations := 0;
   end record;
   type Frames is array (1 .. Max_Depth) of Frame;
   type State is record
      Used  : Natural := 0;
      Depth : Natural range 0 .. Max_Depth := 0;
      Stack : Frames := [others => <>];
      Table : Symbols.Table;
   end record;
   function Valid (P : State; Capacity : Natural) return Boolean
   is (P.Used <= Capacity
       and then Symbols.Valid (P.Table)
       and then (for all J in 1 .. P.Depth => P.Stack (J).First <= Capacity));
   procedure Clear (P : in out State)
   with
     Global => null,
     Always_Terminates,
     Pre    => Symbols.Valid (P.Table),
     Post   => Valid (P, 0);
   --  Empty Field denotes an empty struct field when inside a struct, and
   --  no field elsewhere. Optional annotation names must be nonempty.
   procedure Open
     (Buffer       : in out String;
      P            : in out State;
      Value_Kind   : Container_Kind;
      Status       : in out Status_Type;
      Field        : String := "";
      Annotation_1 : String := "";
      Annotation_2 : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   procedure Open_Event
     (Buffer : in out String;
      P      : in out State;
      Item   : Binary.Event;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   procedure Close
     (Buffer : in out String; P : in out State; Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   procedure String_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : String;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   procedure Blob_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : String;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   procedure Symbol_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : String;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   procedure Unsigned_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : Word;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
   --  Copy a decoded value using the same symbol context. Interning new
   --  names may append to P.Table but must preserve the input SID prefix.
   procedure Event_Value
     (Data   : String;
      Item   : Binary.Event;
      Buffer : in out String;
      P      : in out State;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last
       and then Valid (P, Buffer'Length)
       and then Item.First <= Data'Length
       and then Item.Length <= Data'Length - Item.First,
     Post   => Valid (P, Buffer'Length);
   procedure Boolean_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : Boolean;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post   => Valid (P, Buffer'Length);
end Ion.Builders;
