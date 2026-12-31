with FS_Codecs.Portable;

package body FS_Codecs.Validation
  with SPARK_Mode
is
   function Is_UTF8 (S : String) return Boolean
   is (Portable.Is_UTF8 (S));
end FS_Codecs.Validation;
