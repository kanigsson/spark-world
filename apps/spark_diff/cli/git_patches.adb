with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Unified_Patches;
with Unified_Syntax;

package body Git_Patches is
   use Ada.Strings.Fixed;

   function Starts (Text, Prefix : String) return Boolean
   is (Text'Length >= Prefix'Length
       and then Text (Text'First .. Text'First + Prefix'Length - 1) = Prefix);

   function Is_Git (Patch : String) return Boolean
   is (Starts (Patch, "diff --git "));

   procedure Require (OK : Boolean; Message : String) is
   begin
      if not OK then
         raise Rejected with Message;
      end if;
   end Require;

   --  Git quotes unusual path bytes using C escapes and three octal digits.
   function Decode (Token : String) return String is
      Bytes : Unbounded_String;
      I     : Natural := Token'First + 1;
      N     : Natural;
   begin
      Require (Token'Length > 0, "empty Git path");
      if Token (Token'First) /= '"' then
         Require
           ((for all C of Token => C not in ASCII.NUL | ASCII.HT | '"'),
            "invalid Git path");
         return Token;
      end if;
      Require
        (Token'Length >= 2 and then Token (Token'Last) = '"',
         "unclosed Git path");
      while I < Token'Last loop
         if Token (I) /= '\' then
            Require (Token (I) not in '"' | ASCII.NUL, "invalid quoted path");
            Append (Bytes, Token (I));
         else
            I := I + 1;
            Require (I < Token'Last, "incomplete path escape");
            case Token (I) is
               when '"' | '\'  =>
                  Append (Bytes, Token (I));

               when 'a'        =>
                  Append (Bytes, ASCII.BEL);

               when 'b'        =>
                  Append (Bytes, ASCII.BS);

               when 't'        =>
                  Append (Bytes, ASCII.HT);

               when 'n'        =>
                  Append (Bytes, ASCII.LF);

               when 'v'        =>
                  Append (Bytes, ASCII.VT);

               when 'f'        =>
                  Append (Bytes, ASCII.FF);

               when 'r'        =>
                  Append (Bytes, ASCII.CR);

               when '0' .. '3' =>
                  Require
                    (I + 2 < Token'Last
                     and then (for all C of Token (I + 1 .. I + 2) =>
                                 C in '0' .. '7'),
                     "invalid octal path escape");
                  N := 0;
                  for C of Token (I .. I + 2) loop
                     N := 8 * N + Character'Pos (C) - Character'Pos ('0');
                  end loop;
                  Require (N /= 0, "NUL in Git path");
                  Append (Bytes, Character'Val (N));
                  I := I + 2;

               when others     =>
                  raise Rejected with "unknown path escape";
            end case;
         end if;
         I := I + 1;
      end loop;
      return To_String (Bytes);
   end Decode;

   function Mode (Text : String) return Natural is
   begin
      if Text = "100644" then
         return 8#644#;
      elsif Text = "100755" then
         return 8#755#;
      else
         raise Rejected with "expected a regular Git file mode";
      end if;
   end Mode;

   procedure Next
     (Patch : String; Cursor : in out Positive; File : out File_Change)
   is
      function Line return String is
         E : constant Natural :=
           (if Cursor > Patch'Last
            then 0
            else Index (Patch, "" & ASCII.LF, From => Cursor));
         S : constant Positive := Cursor;
      begin
         Require (E /= 0, "unterminated patch record");
         Cursor := E + 1;
         return Patch (S .. E - 1);
      end Line;

      function Name (Header, Prefix : String) return String is
         S : constant Natural := Header'First + Prefix'Length;
         E : Natural := Header'Last;
      begin
         Require (Starts (Header, Prefix), "missing unified file header");
         -- Git uses a trailing tab to disambiguate paths containing spaces.
         if E >= S and then Header (E) = ASCII.HT then
            E := E - 1;
         end if;
         return Header (S .. E);
      end Name;

      First         : constant Positive := Cursor;
      Header        : constant String := Line;
      Names         : constant String :=
        Header
          (Integer'Min (Header'First + 11, Header'Last + 1) .. Header'Last);
      Indexed       : Boolean := False;
      Metadata_Only : Boolean := True;
      Has_Body      : Boolean := False;

      procedure Set_Paths (A, B : String) is
         Old      : constant String := Decode (A);
         New_Path : constant String := Decode (B);
      begin
         Require
           (Starts (Old, "a/")
            and then Old'Length > 2
            and then Starts (New_Path, "b/")
            and then New_Path'Length > 2,
            "expected a/ and b/ Git paths");
         File.Old_Name :=
           To_Unbounded_String (Old (Old'First + 2 .. Old'Last));
         File.New_Name :=
           To_Unbounded_String
             (New_Path (New_Path'First + 2 .. New_Path'Last));
      end Set_Paths;

      -- A line beginning "--- " may itself be a deleted line. Consume
      -- the declared row counts before recognizing the next file header.
      procedure Read_Hunks is
         Old_Left, New_Left : Natural := 0;
      begin
         while Cursor <= Patch'Last loop
            exit when
              Old_Left = 0
              and then New_Left = 0
              and then (Starts (Patch (Cursor .. Patch'Last), "--- ")
                        or else Is_Git (Patch (Cursor .. Patch'Last)));
            declare
               Row : constant String := Line;
            begin
               Require (Row'Length > 0, "empty unified record");
               case Row (Row'First) is
                  when '@'             =>
                     declare
                        H : constant Unified_Syntax.Header :=
                          Unified_Syntax.Hunk (Row);
                     begin
                        Require
                          (Old_Left = 0 and then New_Left = 0 and then H.Valid,
                           "invalid hunk header");
                        Old_Left := H.Old_File.Count;
                        New_Left := H.New_File.Count;
                     end;

                  when ' ' | '-' | '+' =>
                     if Row (Row'First) /= '+' then
                        Require (Old_Left > 0, "extra old row");
                        Old_Left := Old_Left - 1;
                     end if;
                     if Row (Row'First) /= '-' then
                        Require (New_Left > 0, "extra new row");
                        New_Left := New_Left - 1;
                     end if;

                  when '\'             =>
                     null; -- Apply checks the marker and its placement.

                  when others          =>
                     raise Rejected with "invalid unified record";
               end case;
            end;
         end loop;
         File.Last := Cursor - 1;
      end Read_Hunks;

      procedure Plain_File is
         function Label (H, Prefix : String) return String is
            Tab  : constant Natural := Index (H, "" & ASCII.HT);
            Last : constant Natural := (if Tab = 0 then H'Last else Tab - 1);
         begin
            Require (Starts (H, Prefix), "missing unified file header");
            return Decode (H (H'First + 4 .. Last));
         end Label;
         Second : constant String := Line;
         A      : constant String := Label (Header, "--- ");
         B      : constant String := Label (Second, "+++ ");
      begin
         Require
           (A /= "/dev/null" or else B /= "/dev/null", "missing patch path");
         if A = "/dev/null" then
            File.Action := Create;
            File.New_Mode := 8#644#;
            File.New_Name :=
              To_Unbounded_String
                ((if Starts (B, "b/") then B (B'First + 2 .. B'Last) else B));
            File.Old_Name := File.New_Name;
         elsif B = "/dev/null" then
            File.Action := Delete;
            File.Old_Name :=
              To_Unbounded_String
                ((if Starts (A, "a/") then A (A'First + 2 .. A'Last) else A));
            File.New_Name := File.Old_Name;
         elsif Starts (A, "a/") and then Starts (B, "b/") then
            File.Old_Name := To_Unbounded_String (A (A'First + 2 .. A'Last));
            File.New_Name := To_Unbounded_String (B (B'First + 2 .. B'Last));
         else
            File.Old_Name := To_Unbounded_String (A);
            File.New_Name := To_Unbounded_String (B);
         end if;
         Read_Hunks;
      end Plain_File;

      procedure Body_Paths (A, B : String) is
         -- A missing side uses /dev/null in the unified header. Both
         -- names in the diff --git line then name the surviving path.
         function Opposite (Token : String; Side : Character) return String is
            Copy : String := Token;
            Pos  : constant Natural :=
              Copy'First + Boolean'Pos (Starts (Copy, """"));
         begin
            Require (Pos < Copy'Last, "empty Git path");
            Copy (Pos) := Side;
            return Copy;
         end Opposite;
         Left  : constant String :=
           (if A = "/dev/null" then Opposite (B, 'a') else A);
         Right : constant String :=
           (if B = "/dev/null" then Opposite (A, 'b') else B);
      begin
         Require
           ((A = "/dev/null") = (File.Action = Create)
            and then (B = "/dev/null") = (File.Action = Delete),
            "inconsistent Git creation or deletion");
         Require (Names = Left & " " & Right, "Git path headers disagree");
         Set_Paths (Left, Right);
      end Body_Paths;
   begin
      File := (others => <>);
      if Starts (Header, "--- ") then
         File.First := First;
         Plain_File;
         return;
      end if;
      Require (Is_Git (Header), "expected a Git file section");
      while Cursor <= Patch'Last
        and then not Starts (Patch (Cursor .. Patch'Last), "diff --git ")
      loop
         declare
            Start : constant Natural := Cursor;
            H     : constant String := Line;
         begin
            if Starts (H, "--- ") then
               declare
                  Second : constant String := Line;
               begin
                  Body_Paths (Name (H, "--- "), Name (Second, "+++ "));
               end;
               Has_Body := True;
               File.First := Start;
               Read_Hunks;
               exit;
            elsif Starts (H, "index ") then
               Require (not Indexed, "duplicate index header");
               Indexed := True;
               declare
                  IDs   : constant String := H (H'First + 6 .. H'Last);
                  Sep   : constant Natural := Index (IDs, "..");
                  Space : constant Natural := Index (IDs, " ");
                  Last  : constant Natural :=
                    (if Space = 0 then IDs'Last else Space - 1);
               begin
                  Require
                    (Sep > IDs'First
                     and then Sep + 2 <= Last
                     and then (for all C of IDs (IDs'First .. Sep - 1) =>
                                 C in '0' .. '9' | 'a' .. 'f')
                     and then (for all C of IDs (Sep + 2 .. Last) =>
                                 C in '0' .. '9' | 'a' .. 'f'),
                     "invalid Git index header");
                  declare
                     A : constant String := IDs (IDs'First .. Sep - 1);
                     B : constant String := IDs (Sep + 2 .. Last);
                     -- Git may abbreviate the empty blob ID in either
                     -- repository object format.
                     function Empty_Blob (ID : String) return Boolean
                     is (Starts
                           ("e69de29bb2d1d6434b8b29ae775ad8c2e48c5391", ID)
                         or else Starts
                                   ("473a0f4c3be8a93681a267e3b1e9a7dcda1185436fe141f7749120a303721813",
                                    ID));
                  begin
                     Metadata_Only :=
                       (case File.Action is
                          when Create =>
                            Empty_Blob (B)
                            and then (for all C of A => C = '0'),
                          when Delete =>
                            Empty_Blob (A)
                            and then (for all C of B => C = '0'),
                          when Modify => A = B);
                  end;
                  if Space /= 0 then
                     Require
                       (File.Old_Mode = 0 and then File.New_Mode = 0,
                        "conflicting Git modes");
                     File.Old_Mode := Mode (IDs (Space + 1 .. IDs'Last));
                     File.New_Mode := File.Old_Mode;
                  end if;
               end;
            elsif Starts (H, "new file mode ")
              and then not Indexed
              and then File.Old_Mode = 0
              and then File.New_Mode = 0
            then
               File.Action := Create;
               File.New_Mode := Mode (H (H'First + 14 .. H'Last));
            elsif Starts (H, "deleted file mode ")
              and then not Indexed
              and then File.Old_Mode = 0
              and then File.New_Mode = 0
            then
               File.Action := Delete;
               File.Old_Mode := Mode (H (H'First + 18 .. H'Last));
            elsif Starts (H, "old mode ")
              and then not Indexed
              and then File.Old_Mode = 0
              and then File.New_Mode = 0
            then
               File.Old_Mode := Mode (H (H'First + 9 .. H'Last));
               declare
                  New_Line : constant String := Line;
               begin
                  Require (Starts (New_Line, "new mode "), "missing new mode");
                  File.New_Mode :=
                    Mode (New_Line (New_Line'First + 9 .. New_Line'Last));
               end;
            else
               raise Rejected with "unsupported Git file header";
            end if;
         end;
      end loop;
      if not Has_Body then
         Require
           (File.Old_Mode /= File.New_Mode, "Git text patch has no change");
         Require (Metadata_Only, "missing hunks for changed Git content");
         -- Without unified headers the two names differ only in their prefix.
         declare
            Mid : constant Natural := Names'First + Names'Length / 2;
         begin
            Require
              (Names'Length >= 7 and then Names (Mid) = ' ',
               "invalid Git path pair");
            Set_Paths
              (Names (Names'First .. Mid - 1), Names (Mid + 1 .. Names'Last));
            Require
              (File.Old_Name = File.New_Name, "missing unified file headers");
         end;
         File.First := Cursor;
         File.Last := Cursor - 1;
      end if;
   end Next;

   function Apply (Old, Patch : String) return String is
      type Buffer_Access is access String;
      procedure Free is new Ada.Unchecked_Deallocation (String, Buffer_Access);
      Buffer : Buffer_Access := new String (1 .. Old'Length + Patch'Length);
      Result : Unified_Patches.Outcome;
   begin
      Unified_Patches.Apply (Old, Patch, Buffer.all, Result);
      if not Result.Success then
         raise Rejected with "patch does not apply";
      end if;
      return Bytes : constant String := Buffer (1 .. Result.Length) do
         Free (Buffer);
      end return;
   exception
      when others =>
         Free (Buffer);
         raise;
   end Apply;

   function Apply (Old, Patch : String; File : File_Change) return String is
      subtype Payload is String (1 .. File.Last + 1 - File.First);
   begin
      Require
        (File.Action /= Create or else Old'Length = 0,
         "new file has existing content");
      return
         Bytes : constant String :=
           Apply (Old, Payload (Patch (File.First .. File.Last)))
      do
         Require
           (File.Action /= Delete or else Bytes'Length = 0,
            "deletion leaves content");
      end return;
   end Apply;
end Git_Patches;
