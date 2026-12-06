with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with GNAT.OS_Lib;
with Interfaces.C;
with System;
with GNAT.SHA1;
with GNAT.SHA256;
with Ore.Images;

package body Git_Changes.Backends is
   use Ada.Strings.Unbounded;
   use type Ada.Directories.File_Size;

   procedure Read_File
     (Name              : String;
      Max_Content_Bytes : Positive;
      Content           : out Unbounded_String;
      Error             : out Error_Info)
   is
      use Ada.Streams;
      package IO renames Ada.Streams.Stream_IO;
      use type IO.Count;
      File : IO.File_Type;
   begin
      Content := Null_Unbounded_String;
      Error := (others => <>);
      if not Ada.Directories.Exists (Name) then
         Set_Error
           (Error, Filesystem_Error, "read", "file does not exist: " & Name);
         return;
      end if;
      if Ada.Directories.Size (Name)
        > Ada.Directories.File_Size (Max_Content_Bytes)
      then
         Set_Error
           (Error,
            Resource_Limit,
            "read",
            "content exceeds configured limit: " & Name);
         return;
      end if;

      IO.Open (File, IO.In_File, Name);
      declare
         Current_Size : constant IO.Count := IO.Size (File);
         --  Read in chunks and accumulate on the heap: holding the whole
         --  file in stack objects overflows the caller's task stack on
         --  outputs and sources of a few megabytes.
         Chunk        : Stream_Element_Array (1 .. 64 * 1024);
         Last         : Stream_Element_Offset;
         Total        : IO.Count := 0;
      begin
         if Current_Size > IO.Count (Max_Content_Bytes) then
            IO.Close (File);
            Set_Error
              (Error,
               Resource_Limit,
               "read",
               "content grew beyond configured limit: " & Name);
            return;
         end if;
         loop
            IO.Read (File, Chunk, Last);
            exit when Last < Chunk'First;
            declare
               Text : String (1 .. Natural (Last));
            begin
               for J in Text'Range loop
                  Text (J) :=
                    Character'Val (Chunk (Stream_Element_Offset (J)));
               end loop;
               Append (Content, Text);
            end;
            Total := Total + IO.Count (Last);
            exit when Last < Chunk'Last;
         end loop;
         if Total < Current_Size then
            IO.Close (File);
            Content := Null_Unbounded_String;
            Set_Error (Error, Filesystem_Error, "read", "short read: " & Name);
            return;
         end if;
      end;
      IO.Close (File);
   exception
      when others =>
         if IO.Is_Open (File) then
            IO.Close (File);
         end if;
         Set_Error (Error, Filesystem_Error, "read", "cannot read: " & Name);
   end Read_File;

   procedure Worktree_Entry
     (Repo    : Repository;
      Path    : String;
      Mode    : Read_Mode;
      Limit   : Positive;
      Output  : out Backend_String;
      Is_Link : out Boolean;
      Error   : out Error_Info)
   is
      use Interfaces.C;
      use GNAT.OS_Lib;
      function Open_Entry
        (Root, Name : char_array;
         Target     : System.Address;
         Capacity   : size_t;
         Length     : out int) return int
      with Import, Convention => C, External_Name => "gc_open_entry";

      FD              : File_Descriptor;
      Buffer          : String (1 .. 65536);
      Link_Length     : int;
      Count           : Integer;
      Expected, Total : Large_File_Size := 0;
      Wide            : constant Boolean := Object_Format (Repo) = "sha256";
      SHA1            : GNAT.SHA1.Context := GNAT.SHA1.Initial_Context;
      SHA256          : GNAT.SHA256.Context := GNAT.SHA256.Initial_Context;

      procedure Hash (Data : String) is
      begin
         if Wide then
            GNAT.SHA256.Update (SHA256, Data);
         else
            GNAT.SHA1.Update (SHA1, Data);
         end if;
      end Hash;
   begin
      Output := Null_Unbounded_String;
      Is_Link := False;
      Error := (others => <>);
      if Is_Bare (Repo) or else (for some C of Path => C = ASCII.NUL) then
         Set_Error
           (Error,
            Content_Unavailable,
            "load worktree",
            "invalid worktree path");
         return;
      end if;
      FD :=
        File_Descriptor
          (Open_Entry
             (To_C (Root_Path (Repo)),
              To_C (Path),
              Buffer'Address,
              Buffer'Length,
              Link_Length));
      if Link_Length >= 0 then
         Is_Link := True;
         if Mode = Blob_Fingerprint then
            Output :=
              To_Unbounded_String
                (Git_Blob_Id
                   (Object_Format (Repo),
                    Buffer (1 .. Natural (Link_Length))));
         elsif Natural (Link_Length) <= Limit then
            Output :=
              To_Unbounded_String (Buffer (1 .. Natural (Link_Length)));
         else
            Set_Error
              (Error, Resource_Limit, "load worktree", "link exceeds limit");
         end if;
         return;
      elsif FD = Invalid_FD then
         Set_Error (Error, Filesystem_Error, "load worktree", Errno_Message);
         return;
      end if;

      begin
         if Mode = Blob_Fingerprint then
            Expected := File_Length64 (FD);
            declare
               Size : constant String := Expected'Image;
            begin
               Hash ("blob " & Size (Size'First + 1 .. Size'Last) & ASCII.NUL);
            end;
         end if;
         loop
            Count := Read (FD, Buffer'Address, Buffer'Length);
            exit when Count = 0;
            if Count < 0 then
               Set_Error
                 (Error, Filesystem_Error, "load worktree", Errno_Message);
               exit;
            elsif Mode = Blob_Fingerprint then
               if Large_File_Size (Count) > Expected - Total then
                  Set_Error
                    (Error,
                     Content_Changed,
                     "fingerprint",
                     "file grew during read");
                  exit;
               end if;
               Hash (Buffer (1 .. Count));
               Total := Total + Large_File_Size (Count);
            elsif Count > Limit - Length (Output) then
               Set_Error
                 (Error,
                  Resource_Limit,
                  "load worktree",
                  "content exceeds limit");
               exit;
            else
               Append (Output, Buffer (1 .. Count));
            end if;
         end loop;
      exception
         when others =>
            Close (FD);
            raise;
      end;
      Close (FD);
      if not Success (Error) then
         Output := Null_Unbounded_String;
      elsif Mode = Blob_Fingerprint then
         if Total /= Expected then
            Set_Error
              (Error, Content_Changed, "fingerprint", "file size changed");
         elsif Wide then
            Output := To_Unbounded_String (GNAT.SHA256.Digest (SHA256));
         else
            Output := To_Unbounded_String (GNAT.SHA1.Digest (SHA1));
         end if;
      end if;
   end Worktree_Entry;

   --  Capture files live in the temporary directory, never in the working
   --  tree: a repository under inspection must not gain untracked files
   --  just because it was queried.
   Capture_Serial : Natural := 0;
   procedure Create_Capture
     (FD : out GNAT.OS_Lib.File_Descriptor; Name : out Unbounded_String)
   is
      use GNAT.OS_Lib;
      Dir : constant String :=
        (if Ada.Environment_Variables.Exists ("TMPDIR")
         then Ada.Environment_Variables.Value ("TMPDIR")
         else "/tmp");
      Pid : constant Integer := Pid_To_Integer (Current_Process_Id);
   begin
      for Attempt in 1 .. 1_000 loop
         Capture_Serial := Capture_Serial + 1;
         declare
            Candidate : constant String :=
              Dir
              & "/git_changes-"
              & Ore.Images.Decimal (Integer'Max (0, Pid))
              & "-"
              & Ore.Images.Decimal (Capture_Serial)
              & ".tmp";
         begin
            --  Exclusive creation: a name already taken is simply skipped.
            FD := Create_New_File (Candidate, Binary);
            if FD /= Invalid_FD then
               Name := To_Unbounded_String (Candidate);
               return;
            end if;
         end;
      end loop;
      FD := Invalid_FD;
      Name := Null_Unbounded_String;
   end Create_Capture;

   --  One shell word carrying Value literally: single quotes protect
   --  everything except a single quote itself, which is spliced in as a
   --  quoted-out fragment.
   function Shell_Word (Value : String) return String is
      Result : Unbounded_String := To_Unbounded_String ("'");
   begin
      for C of Value loop
         if C = ''' then
            Append (Result, "'\''");
         else
            Append (Result, C);
         end if;
      end loop;
      Append (Result, "'");
      return To_String (Result);
   end Shell_Word;

   procedure Run_Git
     (Working_Directory : String;
      Arguments         : Argument_Array;
      Max_Output_Bytes  : Positive;
      Operation         : String;
      Output            : out Unbounded_String;
      Error             : out Error_Info)
   is
      use GNAT.OS_Lib;
      Prefix_Count : constant Positive := 7;
      --  The shell, the script, and the program name the script runs: the
      --  captured command is handed to a shell that redirects for it.
      Shell_Count  : constant Positive := 3;
      Args         :
        Argument_List (1 .. Shell_Count + Prefix_Count + Arguments'Length);
      FD           : File_Descriptor;
      Temp         : Unbounded_String;
      Git          : GNAT.OS_Lib.String_Access := Locate_Exec_On_Path ("git");
      Shell        : GNAT.OS_Lib.String_Access := Locate_Exec_On_Path ("sh");
      Spawned      : Boolean;
      Status       : Integer := -1;
      Read_Error   : Error_Info;
      Deleted      : Boolean;

      procedure Release is
      begin
         for Arg of Args loop
            Free (Arg);
         end loop;
         Free (Git);
         Free (Shell);
      end Release;
   begin
      Output := Null_Unbounded_String;
      Error := (others => <>);
      if Git = null then
         Free (Shell);
         Set_Error
           (Error,
            Git_Command_Failed,
            Operation,
            "git executable not found",
            -1);
         return;
      end if;
      if Shell = null then
         Free (Git);
         Set_Error
           (Error, Git_Command_Failed, Operation, "shell not found", -1);
         return;
      end if;

      Create_Capture (FD, Temp);
      if FD = Invalid_FD then
         Free (Git);
         Free (Shell);
         Set_Error
           (Error,
            Filesystem_Error,
            Operation,
            "cannot create temporary output");
         return;
      end if;
      Close (FD);

      --  The redirection belongs to the child, not to this process.
      --
      --  GNAT.OS_Lib's Output_File form of Spawn points THIS process's
      --  standard output and error at the capture file for as long as the
      --  child runs, then puts them back. Nothing in this library's
      --  interface says it takes the process's descriptors over, and in a
      --  program where another task writes to standard output -- a terminal
      --  client drawing frames, most obviously -- that window swallows those
      --  writes: they land in the capture file and never reach the screen,
      --  so whatever they were painting stays on screen as it was. Handing
      --  the command to a shell puts the redirection where it belongs, in
      --  the process being redirected, and leaves this one's descriptors
      --  alone. "$0" and "$@" carry the program and its arguments as
      --  themselves, so no argument is ever read as shell syntax.
      Args (1) := new String'("-c");
      Args (2) :=
        new String'
          ("exec ""$0"" ""$@"" >" & Shell_Word (To_String (Temp)) & " 2>&1");
      Args (3) := new String'(Git.all);
      Args (Shell_Count + 1) := new String'("--no-pager");
      Args (Shell_Count + 2) := new String'("-c");
      Args (Shell_Count + 3) := new String'("color.ui=false");
      Args (Shell_Count + 4) := new String'("-c");
      Args (Shell_Count + 5) := new String'("core.quotepath=false");
      Args (Shell_Count + 6) := new String'("-C");
      Args (Shell_Count + 7) := new String'(Working_Directory);
      for J in Arguments'Range loop
         Args (Shell_Count + Prefix_Count + (J - Arguments'First) + 1) :=
           new String'(To_String (Arguments (J)));
      end loop;

      Status := Spawn (Program_Name => Shell.all, Args => Args);
      Spawned := Status >= 0;
      Release;

      if not Spawned then
         Delete_File (To_String (Temp), Deleted);
         Set_Error
           (Error, Git_Command_Failed, Operation, "could not execute git", -1);
         return;
      end if;

      Read_File (To_String (Temp), Max_Output_Bytes, Output, Read_Error);
      Delete_File (To_String (Temp), Deleted);
      if not Success (Read_Error) then
         Error := Read_Error;
         return;
      end if;
      if Status /= 0 then
         Set_Error
           (Error,
            Git_Command_Failed,
            Operation,
            Trim_Line_End (To_String (Output)),
            Status);
      end if;
   exception
      when others =>
         Set_Error
           (Error,
            Filesystem_Error,
            Operation,
            "backend process failure",
            Status);
   end Run_Git;

   function Trim_Line_End (Value : String) return String is
      Last : Integer := Value'Last;
   begin
      while Last >= Value'First
        and then Value (Last) in Character'Val (10) | Character'Val (13)
      loop
         Last := Last - 1;
      end loop;
      return Value (Value'First .. Last);
   end Trim_Line_End;

   function Digest (Value : String) return String is
      Result : constant GNAT.SHA256.Message_Digest :=
        GNAT.SHA256.Digest (Value);
   begin
      return Result;
   end Digest;

   function Git_Blob_Id (Object_Format, Content : String) return String is
      Image  : constant String := Natural'Image (Content'Length);
      Header : constant String :=
        "blob " & Image (Image'First + 1 .. Image'Last) & ASCII.NUL;
   begin
      if Object_Format = "sha256" then
         declare
            C : GNAT.SHA256.Context := GNAT.SHA256.Initial_Context;
         begin
            GNAT.SHA256.Update (C, Header);
            GNAT.SHA256.Update (C, Content);
            return GNAT.SHA256.Digest (C);
         end;
      else
         declare
            C : GNAT.SHA1.Context := GNAT.SHA1.Initial_Context;
         begin
            GNAT.SHA1.Update (C, Header);
            GNAT.SHA1.Update (C, Content);
            return GNAT.SHA1.Digest (C);
         end;
      end if;
   end Git_Blob_Id;

end Git_Changes.Backends;
