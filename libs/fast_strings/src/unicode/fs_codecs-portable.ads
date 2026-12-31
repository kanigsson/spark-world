with FS_Codecs.UTF8_Model;

package FS_Codecs.Portable
  with Pure, SPARK_Mode, Always_Terminates
is
   function ASCII_Prefix (S : String) return Natural
   with
     Post =>
       ASCII_Prefix'Result <= S'Length
       and then (if ASCII_Prefix'Result < S'Length
                 then S (S'First + ASCII_Prefix'Result) > ASCII.DEL)
       and then (for all J in S'Range =>
                   (if J - S'First < ASCII_Prefix'Result
                    then S (J) <= ASCII.DEL));
   function Is_UTF8 (S : String) return Boolean
   with Post => Is_UTF8'Result = UTF8_Model.Valid (S);
end FS_Codecs.Portable;
