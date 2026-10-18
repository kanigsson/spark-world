with Ion.Binary;
with Ion.Symbols;
with Ion.Builders;

--  Bounded navigation over one stable top-level value. The event payloads
--  continue to refer to the caller's bytes; this does not allocate a DOM.

package Ion.Documents
  with SPARK_Mode
is
   Max_Nodes : constant := 8_192;
   subtype Node_ID is Natural range 0 .. Max_Nodes;
   type Node is record
      Value                             : Binary.Event;
      Parent, First_Child, Next_Sibling : Node_ID := 0;
   end record;
   type Node_Array is array (1 .. Max_Nodes) of Node;
   type Error_Kind is (No_Error, Duplicate_Field, Unknown_Field);
   type Document is record
      Count        : Node_ID := 0;
      Error        : Error_Kind := No_Error;
      Error_Field  : Symbol_ID := 0;
      Error_Offset : Natural := 0;
      Nodes        : Node_Array := [others => <>];
   end record;
   function Valid (D : Document; Length : Natural) return Boolean
   is (for all J in 1 .. D.Count =>
         D.Nodes (J).Value.First <= Length
         and then D.Nodes (J).Value.Length
                  <= Length - D.Nodes (J).Value.First);
   procedure Read
     (Data          : String;
      Table         : Symbols.Table;
      D             : out Document;
      Status        : out Status_Type;
      Unique_Fields : Boolean := False)
   with
     Global => null,
     Always_Terminates,
     Pre    => Data'Last < Positive'Last and then Symbols.Valid (Table),
     Post   => Valid (D, Data'Length);
   procedure Copy_Value
     (Data   : String;
      D      : Document;
      Root   : Node_ID;
      Table  : Symbols.Table;
      Buffer : in out String;
      P      : in out Builders.State;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last
       and then Valid (D, Data'Length)
       and then Symbols.Valid (Table)
       and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   --  Copies a subtree into another symbol context, preserving annotations,
   --  arbitrary-precision scalar payloads and unknown local symbol slots.
   --  Unique_Fields checks known field-name text, including repeated texts
   --  represented by different SIDs. It applies recursively to all structs.
   function Field
     (D : Document; Table : Symbols.Table; Parent : Node_ID; Name : String)
      return Node_ID
   with Global => null, Pre => Symbols.Valid (Table);
end Ion.Documents;
