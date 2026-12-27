--  Keep input tables out of the measured stack frame.

package Search_Calls is
   procedure Initialize;
   procedure Empty
   with Convention => C;
   procedure Small
   with Convention => C;
   procedure Large
   with Convention => C;
   procedure Right
   with Convention => C;
   procedure Mapped
   with Convention => C;
   procedure Words
   with Convention => C;
   function Hits return Natural;
   function Object_Bytes return Natural
   is (0);
end Search_Calls;
