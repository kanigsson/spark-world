with Review_Documents;
with Review_Style;

package Review_Display
  with SPARK_Mode => Off
is
   procedure Show
     (D            : Review_Documents.Document;
      Scheme       : Review_Style.Theme;
      Pager, Color : Boolean);
end Review_Display;
