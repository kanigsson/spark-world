with FS_Codecs.UTF16_Model;

package Fast_Strings.Unicode
  with SPARK_Mode, Always_Terminates
is
   --  Public predicates for clients proving properties of a conversion.
   --  Counts refer to prefixes, independently of either lower bound.
   function Valid_UTF16 (S : Wide_String) return Boolean
   is (FS_Codecs.UTF16_Model.Valid (S))
   with Ghost;

   function Decoded
     (Bytes : String; Units : Wide_String; Byte_Count, Unit_Count : Natural)
      return Boolean
   is (FS_Codecs.UTF16_Model.Decoded (Bytes, Units, Byte_Count, Unit_Count))
   with
     Ghost,
     Pre => Byte_Count <= Bytes'Length and Unit_Count <= Units'Length;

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
       Success = Valid_UTF8 (Source)
       and then (if Success
                 then
                   Written <= Source'Length
                   and then (Written = 0) = (Source'Length = 0)
                   and then Decoded (Source, Target, Source'Length, Written)
                 else Written = 0);

   --  Reserve three bytes per input unit. On success the first
   --  Written bytes are valid UTF-8 and decode to the entire source.
   --  An unpaired surrogate fails the conversion with Written = 0.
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
       Success = Valid_UTF16 (Source)
       and then (if Success
                 then
                   Written in Source'Length .. 3 * Source'Length
                   and then Valid_UTF8
                              (Target
                                 (Target'First .. Target'First - 1 + Written))
                   and then Decoded
                              (Target
                                 (Target'First .. Target'First - 1 + Written),
                               Source,
                               Written,
                               Source'Length)
                 else Written = 0);
end Fast_Strings.Unicode;
