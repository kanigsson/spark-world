with Ion.Builders;
with Ion.Documents;
with Ion.Symbols;

package Stream_Types.Wire
  with SPARK_Mode
is
   Max_Type_Depth : constant := 24;
   function Kind_Name (K : Type_Kind) return String;
   procedure Encode
     (A      : Arena;
      S      : Scheme;
      Buffer : in out String;
      P      : in out Ion.Builders.State;
      Status : in out Ion.Status_Type;
      Field  : String := "scheme")
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last
       and then Ion.Builders.Valid (P, Buffer'Length),
     Post   => Ion.Builders.Valid (P, Buffer'Length);
   --  Imports fresh variables into A. IDs in a wire scheme are local to it.
   procedure Decode
     (Data   : String;
      D      : Ion.Documents.Document;
      Table  : Ion.Symbols.Table;
      Root   : Ion.Documents.Node_ID;
      A      : in out Arena;
      S      : out Scheme;
      Status : in out Ion.Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Ion.Documents.Valid (D, Data'Length) and then Ion.Symbols.Valid (Table);
end Stream_Types.Wire;
