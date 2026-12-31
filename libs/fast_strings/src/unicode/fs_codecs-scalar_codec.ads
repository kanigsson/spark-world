with FS_Codecs.UTF16_Model; use FS_Codecs.UTF16_Model;
with FS_Codecs.UTF8_Model;

package FS_Codecs.Scalar_Codec
  with SPARK_Mode, Always_Terminates
is
   --  Scalar tail and surrogate pairs, including pairs split across
   --  a vector boundary. A lone low surrogate cannot continue a scalar
   --  from the already decoded prefix.
   procedure Convert_One
     (S           : Wide_String;
      I           : Natural;
      T           : in out String;
      O           : Natural;
      Taken, Made : out Natural)
   with
     Inline_Always,
     Pre  =>
       I < S'Length
       and then S'Length <= Natural'Last / 3
       and then T'Length - O >= 3 * (S'Length - I)
       and then Decoded (T, S, O, I),
     Post =>
       (if Taken = 0
        then not UTF16_Model.Valid (S)
        else
          Taken <= S'Length - I
          and then Made in Taken .. 3 * Taken
          and then Decoded (T, S, O + Made, I + Taken));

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
       Success = UTF16_Model.Valid (Source)
       and then (if Success
                 then
                   Written in Source'Length .. 3 * Source'Length
                   and then UTF8_Model.Valid
                              (Target
                                 (Target'First .. Target'First - 1 + Written))
                   and then UTF16_Model.Decoded
                              (Target
                                 (Target'First .. Target'First - 1 + Written),
                               Source,
                               Written,
                               Source'Length)
                 else Written = 0);
end FS_Codecs.Scalar_Codec;
