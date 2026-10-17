with Ion.Binary;
with Ion.Symbols;

package Ion.Reader
  with SPARK_Mode
is
   type State is record
      Position     : Binary.Cursor;
      Symbol_Table : Symbols.Table;
   end record;
   function Valid (P : State; Length : Natural) return Boolean
   is (Binary.Valid (P.Position, Length) and Symbols.Valid (P.Symbol_Table));
   --  User events only: version markers and local symbol tables are applied
   --  internally. A shared-table import requiring a catalog reports
   --  Missing_Symbol_Table instead of inventing symbol text.
   procedure Next
     (Data   : String;
      P      : in out State;
      Item   : out Binary.Event;
      Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    => Data'Last < Positive'Last and then Valid (P, Data'Length),
     Post   =>
       Valid (P, Data'Length)
       and then Item.First <= Data'Length
       and then Item.Length <= Data'Length - Item.First;
   --  Reuse after End_Stream with a fresh top-level encoding; keeps symbols.
   procedure Refill (P : in out State)
   with
     Global => null,
     Always_Terminates,
     Pre    => P.Position.Depth = 0 and Symbols.Valid (P.Symbol_Table),
     Post   => Valid (P, 0);
end Ion.Reader;
