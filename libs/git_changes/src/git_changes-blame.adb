with Ada.Calendar;
with Ada.Calendar.Formatting;
with Git_Changes.Backends;
with Git_Changes.Core.Blame;
with Git_Changes.Core.Validation;

package body Git_Changes.Blame is
   use Ada.Strings.Unbounded;

   HT : constant Character := Character'Val (9);
   LF : constant Character := Character'Val (10);

   function Arg (Value : String) return Unbounded_String
   renames To_Unbounded_String;

   function Count (Item : Annotation) return Natural
   is (Natural (Item.Lines.Length));
   function Commit_Id (Item : Annotation; Line : Positive) return String
   is (To_String (Item.Lines (Line).Identity));
   function Is_Uncommitted (Item : Annotation; Line : Positive) return Boolean
   is (Git_Changes.Core.Validation.Is_All_Zero (Commit_Id (Item, Line)));
   function Original_Line (Item : Annotation; Line : Positive) return Positive
   is (Item.Lines (Line).Original);
   function Original_Path
     (Item : Annotation; Line : Positive) return Byte_String
   is (To_String (Item.Lines (Line).Path));
   function Author (Item : Annotation; Line : Positive) return Byte_String
   is (To_String (Item.Lines (Line).Wrote));
   function Author_Date (Item : Annotation; Line : Positive) return String
   is (To_String (Item.Lines (Line).Date));
   function Summary (Item : Annotation; Line : Positive) return Byte_String
   is (To_String (Item.Lines (Line).Title));

   --  Seconds since the epoch, as the porcelain reports an author time, to
   --  the calendar date they fall on in UTC. An unreadable value yields no
   --  date rather than a wrong one.
   function Date_Of (Seconds : String) return String is
      use type Ada.Calendar.Time;
      Value : Natural;
      Valid : Boolean;
   begin
      Git_Changes.Core.Validation.Parse_Natural (Seconds, Value, Valid);
      if not Valid then
         return "";
      end if;
      declare
         Epoch : constant Ada.Calendar.Time :=
           Ada.Calendar.Formatting.Time_Of
             (1970, 1, 1, 0, 0, 0, Time_Zone => 0);
         Image : constant String :=
           Ada.Calendar.Formatting.Image
             (Epoch + Duration (Value), Time_Zone => 0);
      begin
         return Image (Image'First .. Image'First + 9);
      end;
   exception
      when others =>
         return "";
   end Date_Of;

   procedure Load
     (Repository : Git_Changes.Repository;
      Snapshot   : Git_Changes.Snapshots.Snapshot;
      Path       : Byte_String;
      Options    : Capture_Options := Default_Options;
      Result     : out Annotation;
      Error      : out Error_Info)
   is
      Output : Unbounded_String;
   begin
      Result := (Lines => Entry_Vectors.Empty_Vector);
      case Git_Changes.Snapshots.Kind (Snapshot) is
         when Index_Endpoint    =>
            Set_Error
              (Error,
               Unsupported_Comparison,
               "blame",
               "the index cannot be annotated");
            return;

         when Tree_Endpoint     =>
            --  Blame has no --end-of-options, so a revision that could be
            --  read as an option is refused rather than passed on.
            declare
               Named : constant String :=
                 Git_Changes.Snapshots.Revision (Snapshot);
            begin
               if Named'Length = 0 or else Named (Named'First) = '-' then
                  Set_Error
                    (Error,
                     Unresolved_Revision,
                     "blame",
                     "not a revision: " & Named);
                  return;
               end if;
            end;
            Git_Changes.Backends.Run_Git
              (Root_Path (Repository),
               [Arg ("--literal-pathspecs"),
                Arg ("blame"),
                Arg ("--line-porcelain"),
                Arg (Git_Changes.Snapshots.Revision (Snapshot)),
                Arg ("--"),
                Arg (Path)],
               Options.Max_Output_Bytes,
               "blame",
               Output,
               Error);

         when Worktree_Endpoint =>
            Git_Changes.Backends.Run_Git
              (Root_Path (Repository),
               [Arg ("--literal-pathspecs"),
                Arg ("blame"),
                Arg ("--line-porcelain"),
                Arg ("--"),
                Arg (Path)],
               Options.Max_Output_Bytes,
               "blame",
               Output,
               Error);
      end case;
      if not Success (Error) then
         return;
      end if;

      declare
         Raw     : constant String := To_String (Output);
         First   : Positive := Raw'First;
         Current : Line_Entry;
         Open    : Boolean := False;

         function Value (Line, Key : String) return String
         is (Line (Line'First + Key'Length + 1 .. Line'Last));

         function Has_Key (Line, Key : String) return Boolean
         is (Line'Length > Key'Length
             and then Line (Line'First .. Line'First + Key'Length - 1) = Key
             and then Line (Line'First + Key'Length) = ' ');

         procedure Take (Line : String) is
            Id_Last         : Natural;
            Original, Final : Natural;
            Valid           : Boolean;
         begin
            if not Open then
               Git_Changes.Core.Blame.Parse_Header
                 (Line, Id_Last, Original, Final, Valid);
               if not Valid then
                  return;
               end if;
               Current :=
                 (Identity =>
                    To_Unbounded_String (Line (Line'First .. Id_Last)),
                  Original => Original,
                  others   => <>);
               Open := True;
            elsif Line'Length > 0 and then Line (Line'First) = HT then
               --  The line's own text closes its entry.
               Result.Lines.Append (Current);
               Open := False;
            elsif Has_Key (Line, "author") then
               Current.Wrote := To_Unbounded_String (Value (Line, "author"));
            elsif Has_Key (Line, "author-time") then
               Current.Date :=
                 To_Unbounded_String (Date_Of (Value (Line, "author-time")));
            elsif Has_Key (Line, "summary") then
               Current.Title := To_Unbounded_String (Value (Line, "summary"));
            elsif Has_Key (Line, "filename") then
               Current.Path := To_Unbounded_String (Value (Line, "filename"));
            end if;
         end Take;
      begin
         for J in Raw'Range loop
            if Raw (J) = LF then
               Take (Raw (First .. J - 1));
               First := J + 1;
            end if;
         end loop;
         if First <= Raw'Last then
            Take (Raw (First .. Raw'Last));
         end if;
      end;
   end Load;

end Git_Changes.Blame;
