with Ion; use Ion;
with Ion.Binary;
with Ion.Symbols;

--  Presentation policy for the versioned command protocol. All storage is
--  caller-owned; malformed or extended shapes fall back to generic Ion text.

package Display_Rendering
  with SPARK_Mode
is
   function Recognized
     (Root : Binary.Event; Table : Symbols.Table) return Boolean
   with Global => null, Pre => Symbols.Valid (Table);
   procedure Render
     (Data    : String;
      Root    : Binary.Event;
      Table   : Symbols.Table;
      Buffer  : in out String;
      Used    : out Natural;
      Handled : out Boolean;
      Status  : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Data'Last < Positive'Last
       and then Symbols.Valid (Table)
       and then Root.First <= Data'Length
       and then Root.Length <= Data'Length - Root.First,
     Post   => Used <= Buffer'Length;
end Display_Rendering;
