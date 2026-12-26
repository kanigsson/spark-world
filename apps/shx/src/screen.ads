with Tui.Surface;

package Screen
  with SPARK_Mode => Off
is
   procedure Paint
     (Frame : in out Tui.Surface.Surface; Name : String; Failed : Boolean);
end Screen;
