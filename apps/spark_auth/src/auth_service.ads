with Interfaces.C;
with Interfaces.C.Strings;
with System;

package Auth_Service is
   procedure Load (App, Path : String);
   function Handle
     (Context      : System.Address;
      UI           : Interfaces.C.int;
      Path, Method : Interfaces.C.Strings.chars_ptr) return Interfaces.C.int
   with Export, Convention => C, External_Name => "auth_handle";
end Auth_Service;
