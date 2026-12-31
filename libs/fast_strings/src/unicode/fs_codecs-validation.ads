with FS_Codecs.UTF8_Model;

package FS_Codecs.Validation
  with Pure, SPARK_Mode, Always_Terminates
is
   function Is_UTF8 (S : String) return Boolean
   with Post => Is_UTF8'Result = UTF8_Model.Valid (S);
end FS_Codecs.Validation;
