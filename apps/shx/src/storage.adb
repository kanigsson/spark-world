with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with GNAT.SHA256;
with Interfaces.C;
use type Interfaces.C.int;
with System;
with Codec;

package body Storage is
   subtype Int is Interfaces.C.int;
   function Lock (Dir, Name : String) return Int
   with Import, Convention => C, External_Name => "shx_lock";
   function Read
     (Name : String; Data : System.Address; Capacity : Int) return Int
   with Import, Convention => C, External_Name => "shx_read";
   function Write
     (Name     : String;
      Data     : System.Address;
      Size     : Int;
      Original : System.Address;
      Old_Size : Int) return Int
   with Import, Convention => C, External_Name => "shx_write";
   function Remove (Name : String) return Int
   with Import, Convention => C, External_Name => "shx_remove";

   Path, Backup : Unbounded_String;
   Base         : String (1 .. 4 * Max);
   Base_Size    : Int := -1;
   Raw          : Codec.Bytes := [others => ASCII.NUL];
   CRLF         : Boolean := False;
   function Fingerprint return Drafts.Digest
   is (if Base_Size = -1
       then String'(1 .. 64 => '-')
       else GNAT.SHA256.Digest (Base (1 .. Integer (Base_Size))));

   procedure Decode
     (Data    : String;
      B       : out Text;
      N       : out Editing.Length;
      Windows : out Boolean)
   is
      Error : Codec.Status;
   begin
      Codec.Decode (Data, B, N, Windows, Error);
      case Error is
         when Codec.OK           =>
            null;

         when Codec.Too_Large    =>
            raise File_Error with "file exceeds 262144 characters";

         when Codec.Bad_Endings  =>
            raise File_Error with "mixed or unsupported line endings";

         when Codec.Invalid_UTF8 =>
            raise File_Error with "expected UTF-8 text without NUL";
      end case;
   end Decode;

   procedure Open
     (Name  : String;
      B     : out Text;
      N     : out Editing.Length;
      Found : out Recovery)
   is
      package Env renames Ada.Environment_Variables;
      package D renames Ada.Directories;
      State  : constant String := Env.Value ("XDG_STATE_HOME", "");
      Parent : constant String :=
        (if State /= "" and then State (State'First) = '/'
         then State
         else Env.Value ("HOME") & "/.local/state");
      Dir    : constant String := Parent & "/shx";
      Full   : constant String :=
        D.Full_Name (D.Containing_Directory (Name))
        & "/"
        & D.Simple_Name (Name);
      Key    : constant String := Dir & "/" & GNAT.SHA256.Digest (Full);
      Size   : Int;
   begin
      if not D.Exists (Parent) then
         D.Create_Path (Parent);
      end if;
      if Lock (Dir & ASCII.NUL, Key & ".lock" & ASCII.NUL) /= 0 then
         raise File_Error
           with "already open or private recovery directory unavailable";
      end if;
      Path := To_Unbounded_String (Full & ASCII.NUL);
      Backup := To_Unbounded_String (Key & ".recover" & ASCII.NUL);
      Base_Size := Read (To_String (Path), Base'Address, Base'Length);
      if Base_Size = -2 then
         raise File_Error
           with "cannot read file (too large, linked or not a regular file)";
      end if;
      Decode (Base (1 .. Integer'Max (0, Integer (Base_Size))), B, N, CRLF);
      Size := Read (To_String (Backup), Raw'Address, Raw'Length);
      Found := Drafts.Classify (Raw, Integer (Size), Fingerprint);
      if Drafts."=" (Found, Drafts.Unreadable) then
         raise File_Error with "unreadable recovery file " & Key & ".recover";
      end if;
   end Open;

   procedure Restore (B : out Text; N : out Editing.Length; S : out Selection)
   is
      Size          : constant Int :=
        Read (To_String (Backup), Raw'Address, Raw'Length);
      Error         : Codec.Status;
      Windows, Good : Boolean;
   begin
      Drafts.Unpack
        (Raw, Integer'Max (0, Integer (Size)), B, N, S, Windows, Error, Good);
      if not Good then
         raise File_Error with "invalid recovery file";
      end if;
      CRLF := Windows;
   end Restore;

   procedure Snapshot (B : Text; N : Editing.Length; S : Selection) is
      Size : Natural;
   begin
      Drafts.Pack (Fingerprint, B, N, S, CRLF, Raw, Size);
      if Write
           (To_String (Backup),
            Raw'Address,
            Int (Size),
            System.Null_Address,
            -2)
        /= 0
      then
         raise File_Error with "recovery write failed";
      end if;
   end Snapshot;

   procedure Discard is
   begin
      if Remove (To_String (Backup)) /= 0 then
         raise File_Error with "cannot remove recovery file";
      end if;
   end Discard;

   procedure Save (B : Text; N : Editing.Length) is
      Size : Natural := 0;
   begin
      Codec.Encode (B, N, CRLF, Raw, Size);
      case Write
             (To_String (Path),
              Raw'Address,
              Int (Size),
              Base'Address,
              Base_Size)
      is
         when 0      =>
            Base (1 .. Size) := Raw (1 .. Size);
            Base_Size := Int (Size);

         when -2     =>
            raise Conflict with "file changed on disk, save refused";

         when others =>
            raise File_Error with "write failed, file unchanged";
      end case;
   end Save;
end Storage;
