with UTF16_Model;
with UTF8_Model;

package SIMD_Unicode
  with SPARK_Mode, Always_Terminates
is
   function Is_UTF8 (Source : String) return Boolean
   with Post => Is_UTF8'Result = UTF8_Model.Valid (Source);

   --  UTF-16 is in native Wide_Character units. Reserve worst-case capacity.
   --  On success read only the first Written elements. On failure the
   --  destination is unspecified and Written is zero.
   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   with
     Pre  => Target'Length >= Source'Length,
     Post =>
       Success = UTF8_Model.Valid (Source)
       and then (if Success
                 then
                   Written <= Source'Length
                   and then (Written = 0) = (Source'Length = 0)
                   and then UTF16_Model.Decoded
                              (Source, Target, Source'Length, Written)
                 else Written = 0);

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean)
   with
     Pre  =>
       Source'Length <= Natural'Last / 3
       and then Target'Length >= 3 * Source'Length,
     Post =>
       (if Success
        then Written in Source'Length .. 3 * Source'Length
        else Written = 0);
end SIMD_Unicode;
