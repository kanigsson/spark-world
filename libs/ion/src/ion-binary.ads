package Ion.Binary
  with SPARK_Mode
is
   --  A cursor walks a stable caller-owned byte buffer. The stream adapter
   --  may refill between top-level values, retaining the symbol context.
   type Event_Kind is (Scalar, Container_Start, Container_End, Version);
   type Event is record
      Event_Type       : Event_Kind := Scalar;
      Value_Kind       : Kind := Null_Kind;
      Is_Null          : Boolean := False;
      Negative         : Boolean := False;
      Bool             : Boolean := False;
      Field            : Symbol_ID := 0;
      Has_Field        : Boolean := False;
      Annotations      : Annotation_Array := [others => 0];
      Annotation_Count : Natural range 0 .. Max_Annotations := 0;
      First            : Natural := 0;
      Length           : Natural := 0;
      Depth            : Natural range 0 .. Max_Depth := 0;
   end record;
   type Frame is record
      Ending     : Natural := 0;
      Value_Kind : Container_Kind := List_Kind;
      Ordered    : Boolean := False;
      Last_Field : Natural := 0;
   end record;
   type Frame_Array is array (1 .. Max_Depth) of Frame;
   type Cursor is record
      Pos          : Natural := 0;
      Depth        : Natural range 0 .. Max_Depth := 0;
      Stack        : Frame_Array := [others => <>];
      Version_Seen : Boolean := False;
   end record;
   function Valid (P : Cursor; Length : Natural) return Boolean
   is (P.Pos <= Length
       and then (for all J in 1 .. P.Depth => P.Stack (J).Ending <= Length));
   procedure Next
     (Data   : String;
      P      : in out Cursor;
      Item   : out Event;
      Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Data'Last < Positive'Last and then Valid (P, Data'Length),
     Post   =>
       Valid (P, Data'Length)
       and then P.Pos >= P.Pos'Old
       and then (if Status = OK
                 then P.Pos > P.Pos'Old or else P.Depth < P.Depth'Old)
       and then (if Status = OK
                 then
                   (if Item.Event_Type = Container_Start
                    then
                      P.Depth = Item.Depth + 1
                      and then P.Depth = P.Depth'Old + 1
                    elsif Item.Event_Type = Container_End
                    then
                      P.Depth = Item.Depth and then P.Depth + 1 = P.Depth'Old
                    else P.Depth = Item.Depth and then P.Depth = P.Depth'Old))
       and then (if Status = OK
                   and then Item.Value_Kind in Container_Kind
                   and then Item.Event_Type = Scalar
                 then Item.Is_Null)
       and then (if Status = OK and then Item.Event_Type = Container_Start
                 then not Item.Is_Null)
       and then Item.First <= Data'Length
       and then Item.Length <= Data'Length - Item.First;
   procedure Validate (Data : String; Status : out Status_Type)
   with Global => null, Always_Terminates, Pre => Data'Last < Positive'Last;
   --  Required bytes for the first top-level encoding. Need_Input means
   --  its header is incomplete. The complete body is not needed here.
   procedure Encoded_Length
     (Data : String; Length : out Natural; Status : out Status_Type)
   with Global => null, Always_Terminates;
   --  Encode the wire representation of one value. Data is the scalar's raw
   --  magnitude/representation or a container's encoded children. The result
   --  is validated before success. SIDs use the caller's symbol context.
   procedure Write
     (Value_Kind : Kind;
      Data       : String;
      Buffer     : in out String;
      Used       : in out Natural;
      Status     : in out Status_Type;
      Is_Null    : Boolean := False;
      Negative   : Boolean := False;
      Bool       : Boolean := False)
   with
     Global => null,
     Always_Terminates,
     Pre    => Buffer'Last < Positive'Last and then Used <= Buffer'Length,
     Post   => Used <= Buffer'Length and Used >= Used'Old;
   procedure Annotate
     (Annotations   : Annotation_Array;
      Count         : Natural;
      Encoded_Value : String;
      Buffer        : in out String;
      Used          : in out Natural;
      Status        : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Count <= Max_Annotations and then Used <= Buffer'Length,
     Post   => Used <= Buffer'Length and Used >= Used'Old;
end Ion.Binary;
