with Tui.Surface;
with Tui.Input;

package Host
  with SPARK_Mode => Off
is
   procedure Open (Name : String);
   procedure Paint
     (Frame : in out Tui.Surface.Surface; Name : String; Failed : Boolean);
   procedure Handle
     (Event : Tui.Input.Key_Event;
      Rows  : Tui.Surface.Row_Index;
      Quit  : out Boolean);
   function E_Ink return Boolean;
   function Pending return Boolean;
   procedure Checkpoint;
end Host;
