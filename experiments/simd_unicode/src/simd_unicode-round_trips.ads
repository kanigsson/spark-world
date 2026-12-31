with UTF8_Model;
with UTF16_Model;

--  Proof clients of the public conversion contracts. Each intermediate
--  slice contains exactly the bytes or code units from the first call.

package SIMD_Unicode.Round_Trips
  with SPARK_Mode, Ghost, Always_Terminates
is
   procedure From_UTF8
     (Source  : String;
      Via     : in out Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean)
   with
     Pre  =>
       UTF8_Model.Valid (Source)
       and then Source'Length <= Natural'Last / 3
       and then Via'Length >= Source'Length
       and then Target'Length >= 3 * Source'Length,
     Post =>
       Success
       and then Written = Source'Length
       and then Target (Target'First .. Target'First - 1 + Written) = Source;

   procedure From_UTF16
     (Source  : Wide_String;
      Via     : in out String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   with
     Pre  =>
       UTF16_Model.Valid (Source)
       and then Source'Length <= Natural'Last / 3
       and then Via'Length >= 3 * Source'Length
       and then Target'Length >= 3 * Source'Length,
     Post =>
       Success
       and then Written = Source'Length
       and then Target (Target'First .. Target'First - 1 + Written) = Source;
end SIMD_Unicode.Round_Trips;
