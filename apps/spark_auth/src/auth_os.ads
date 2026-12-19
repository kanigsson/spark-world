with Auth_Inputs;  use Auth_Inputs;
with Interfaces.C; use Interfaces.C;
with Interfaces.C.Strings;
with System;

--  Only synchronous calls. C borrows the supplied buffers for the call.

package Auth_OS is
   function Init return int
   with Import, Convention => C, External_Name => "sodium_init";
   function Serve (Dir : char_array) return int
   with Import, Convention => C, External_Name => "auth_serve";
   function Now return Long_Long_Integer
   with Import, Convention => C, External_Name => "auth_now";
   function Bucket (Peer : char_array) return int
   with Import, Convention => C, External_Name => "auth_peer";
   function Valid_Hash (Hash : char_array) return int
   with Import, Convention => C, External_Name => "auth_valid_hash";
   function Check
     (Hash : char_array; Password : System.Address; Length : unsigned)
      return int
   with Import, Convention => C, External_Name => "auth_password";
   procedure Generate (Value : out Token)
   with Import, Convention => C, External_Name => "auth_random";
   procedure Hash (Key : out Digest; Value : Token)
   with Import, Convention => C, External_Name => "auth_digest";
   type Field is
     (Host,
      App,
      Original_Method,
      Origin,
      Site,
      Mode,
      Dest,
      Peer,
      Content_Type,
      Original_Path,
      Cookie,
      Payload,
      Request_Id);
   function Get
     (Context : System.Address; Id : unsigned)
      return Interfaces.C.Strings.chars_ptr
   with Import, Convention => C, External_Name => "auth_field";
   function Send
     (Context                      : System.Address;
      Code                         : unsigned;
      User, Location, Cookie, HTML : char_array) return int
   with Import, Convention => C, External_Name => "auth_send";
end Auth_OS;
