with Editing; use Editing;
with Tui.Input;

--  One session. The terminal only reads the document and dispatches events.

package Editor
  with SPARK_Mode => Off
is
   B        : Text;
   N        : Length;
   S        : Selection;
   type Mode is
     (Normal, Selecting, Inserting, Command_Line, Searching, Recovering);
   Current  : Mode := Normal;
   Revision : Natural := 0;
   function Modified return Boolean;
   function Status return Wide_Wide_String;
   procedure Open (Path : String);
   procedure Handle (Key : Tui.Input.Key_Event; Quit : out Boolean);
   function Pending return Boolean;
   procedure Checkpoint;
end Editor;
