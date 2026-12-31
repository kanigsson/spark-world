with SIMD_CPU;
with UTF16_Model;
with UTF8_Model;

--  Compile the same algorithms for both targets. The public dispatcher
--  establishes the feature precondition. Keep these calls out of line
--  so AVX instructions cannot leak into baseline code.

generic
   Use_AVX2 : Boolean;
package Unicode_Backend with SPARK_Mode, Always_Terminates is
   function Is_UTF8 (Source : String) return Boolean
   with
     No_Inline,
     Pre  => (if Use_AVX2 then SIMD_CPU.Has_AVX2),
     Post => Is_UTF8'Result = UTF8_Model.Valid (Source);

   --  UTF-16 is in native Wide_Character units. Reserve worst-case capacity.
   --  On success read only the first Written elements. On failure the
   --  destination is unspecified and Written is zero.
   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   with
     No_Inline,
     Pre  =>
       (if Use_AVX2 then SIMD_CPU.Has_AVX2)
       and then Target'Length >= Source'Length,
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
     No_Inline,
     Pre  =>
       (if Use_AVX2 then SIMD_CPU.Has_AVX2)
       and then Source'Length <= Natural'Last / 3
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
end Unicode_Backend;
