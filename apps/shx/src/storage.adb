with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with GNAT.SHA256;
with Interfaces.C;
use type Interfaces.C.int;
with System;
with Tui.UTF8;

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
   Raw          : String (1 .. Base'Length + 128);
   CRLF         : Boolean := False;
   function Fingerprint return String
   is (if Base_Size = -1
       then String'(1 .. 64 => '-')
       else GNAT.SHA256.Digest (Base (1 .. Integer (Base_Size))));

   procedure Decode (Bytes : String; B : out Text; N : out Editing.Length) is
      I       : Positive := Bytes'First;
      function Octet (Offset : Natural) return Tui.Byte
      is (if I + Offset > Bytes'Last
          then 0
          else Character'Pos (Bytes (I + Offset)));
      Size    : Natural;
      Seen_LF : Boolean := False;
   begin
      N := 0;
      CRLF := False;
      while I <= Bytes'Last loop
         if N = Max then
            raise File_Error with "file exceeds 262144 characters";
         end if;
         if Bytes (I) = ASCII.CR then
            if I = Bytes'Last
              or else Bytes (I + 1) /= ASCII.LF
              or else (Seen_LF and not CRLF)
            then
               raise File_Error with "mixed or unsupported line endings";
            end if;
            CRLF := True;
            I := I + 1;
         elsif CRLF and then Bytes (I) = ASCII.LF then
            raise File_Error with "mixed line endings";
         end if;
         Seen_LF := Seen_LF or Bytes (I) = ASCII.LF;
         Size :=
           Tui.UTF8.Sequence_Length
             (Octet (0), Octet (1), Octet (2), Octet (3), Bytes'Last - I + 1);
         if Size = 0 or else Bytes (I) = ASCII.NUL then
            raise File_Error with "expected UTF-8 text without NUL";
         end if;
         N := N + 1;
         B (N) :=
           Wide_Wide_Character'Val
             (Tui.UTF8.Value
                (Octet (0), Octet (1), Octet (2), Octet (3), Size));
         I := I + Size;
      end loop;
      B (N + 1 .. Max) := [others => ' '];
   end Decode;

   procedure Encode (B : Text; N : Editing.Length; Size : in out Natural) is
   begin
      for I in 1 .. N loop
         if CRLF and B (I) = LF then
            Size := Size + 1;
            Raw (Size) := ASCII.CR;
         end if;
         declare
            Bytes : constant String := Tui.UTF8.Encode (B (I));
         begin
            Raw (Size + 1 .. Size + Bytes'Length) := Bytes;
            Size := Size + Bytes'Length;
         end;
      end loop;
   end Encode;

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
      Decode (Base (1 .. Integer'Max (0, Integer (Base_Size))), B, N);
      Size := Read (To_String (Backup), Raw'Address, Raw'Length);
      if Size = -1 then
         Found := None;
      elsif Size < 65 then
         raise File_Error with "unreadable recovery file " & Key & ".recover";
      elsif Raw (1 .. 64) = Fingerprint then
         Found := Available;
      else
         Found := Changed;
      end if;
   end Open;

   procedure Restore (B : out Text; N : out Editing.Length; S : out Selection)
   is
      Size : constant Int :=
        Read (To_String (Backup), Raw'Address, Raw'Length);
      Pos  : Positive := 65;
      function Field return Position is
         I : constant Positive := Pos;
      begin
         Pos := Pos + 1;
         while Raw (Pos) in '0' .. '9' loop
            Pos := Pos + 1;
         end loop;
         return Position'Value (Raw (I .. Pos - 1));
      end Field;
   begin
      S.Anchor := Field;
      S.Head := Field;
      if Pos > Integer (Size) or else Raw (Pos) /= ASCII.LF then
         raise File_Error;
      end if;
      Decode (Raw (Pos + 1 .. Integer (Size)), B, N);
      if Last (S) > N + 1 then
         raise File_Error;
      end if;
   end Restore;

   procedure Snapshot (B : Text; N : Editing.Length; S : Selection) is
      Header : constant String :=
        Fingerprint & S.Anchor'Image & S.Head'Image & ASCII.LF;
      Size   : Natural := Header'Length;
   begin
      Raw (1 .. Size) := Header;
      Encode (B, N, Size);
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
      Encode (B, N, Size);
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
            raise File_Error with "file changed on disk, save refused";

         when others =>
            raise File_Error with "write failed, file unchanged";
      end case;
   end Save;
end Storage;
