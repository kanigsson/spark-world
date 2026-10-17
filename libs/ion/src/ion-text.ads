with Ion.Binary;
with Ion.Symbols;

package Ion.Text
  with SPARK_Mode
is
   type Render_Frame is record
      Value_Kind : Container_Kind := List_Kind;
      Has_Value  : Boolean := False;
   end record;
   type Render_Frames is array (1 .. Max_Depth) of Render_Frame;
   type State is record
      Depth : Natural range 0 .. Max_Depth := 0;
      Stack : Render_Frames := [others => <>];
   end record;
   --  Quoted strings/symbols escape all control characters and non-ASCII
   --  scalars. Byte_Mode is for clobs, which contain bytes rather than UTF-8.
   procedure Quoted
     (Data      : String;
      Quote     : Character;
      Buffer    : in out String;
      Used      : in out Natural;
      Status    : in out Status_Type;
      Byte_Mode : Boolean := False)
   with
     Global => null,
     Always_Terminates,
     Pre    => Used <= Buffer'Length and Quote in '"' | ''',
     Post   => Used <= Buffer'Length;
   procedure Write_Event
     (Data         : String;
      Item         : Binary.Event;
      Symbol_Table : Symbols.Table;
      P            : in out State;
      Buffer       : in out String;
      Used         : in out Natural;
      Status       : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Used <= Buffer'Length
       and then Symbols.Valid (Symbol_Table)
       and then Item.First <= Data'Length
       and then Item.Length <= Data'Length - Item.First,
     Post   => Used <= Buffer'Length;
end Ion.Text;
