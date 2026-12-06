with Git_Changes.Snapshots;
with Git_Changes.Backends;

package body Git_Changes.Contents is
   use Ada.Strings.Unbounded;

   function Same_Lines
     (Format : String; Raw_Hash, Git_Hash, Bytes : Unbounded_String)
      return Boolean
   is
      --  Git can diff the result of arbitrary clean filters. Recognize byte
      --  equality and the usual CRLF conversion; both preserve LF positions
      --  in line numbering. Reject other representations for byte references.
      Normalized : Unbounded_String;
      Start      : Positive := 1;
   begin
      if Raw_Hash = Git_Hash then
         return True;
      end if;
      if Length (Git_Hash) = 0 then
         return False;
      end if;
      declare
         Text : constant String := To_String (Bytes);
      begin
         for I in 1 .. Text'Last - 1 loop
            if Text (I) = ASCII.CR and then Text (I + 1) = ASCII.LF then
               Append (Normalized, Text (Start .. I - 1));
               Start := I + 1;
            end if;
         end loop;
         if Start = 1 then
            return False;
         end if;
         Append (Normalized, Text (Start .. Text'Last));
      end;
      return
        Git_Changes.Backends.Git_Blob_Id (Format, To_String (Normalized))
        = To_String (Git_Hash);
   end Same_Lines;

   procedure Load
     (Changes : Change_Set;
      File    : Positive;
      Which   : Side;
      Content : out Unbounded_String;
      Error   : out Error_Info) is
   begin
      Load
        (Changes,
         File,
         Which,
         Content,
         Error,
         Require_Span_Coordinates => False);
   end Load;

   procedure Load
     (Changes                  : Change_Set;
      File                     : Positive;
      Which                    : Side;
      Content                  : out Unbounded_String;
      Error                    : out Error_Info;
      Require_Span_Coordinates : Boolean)
   is
      Stored : constant Stored_File := Changes.Files (File);
      Args   : Git_Changes.Backends.Argument_Array (1 .. 3);
   begin
      Content := Null_Unbounded_String;
      Error := (others => <>);

      if Which = Old_Side and then Stored.Old_Object_Present then
         Args :=
           [To_Unbounded_String ("cat-file"),
            To_Unbounded_String ("blob"),
            Stored.Old_Object];
         Git_Changes.Backends.Run_Git
           (Root_Path (Changes.Repo),
            Args,
            Changes.Limits.Max_Content_Bytes,
            "load old content",
            Content,
            Error);
      elsif Which = New_Side
        and then Changes.New_State.Endpoint_Type = Worktree_Endpoint
        and then Stored.New_Path_Present
      then
         Snapshots.Load
           (Changes.Repo,
            Snapshots.Worktree,
            To_String (Stored.New_Path),
            Changes.Limits,
            Content,
            Error);
         if Success (Error)
           and then Length (Stored.Worktree_Fingerprint) > 0
           and then Git_Changes.Backends.Git_Blob_Id
                      (Object_Format (Changes.Repo), To_String (Content))
                    /= To_String (Stored.Worktree_Fingerprint)
         then
            Content := Null_Unbounded_String;
            Set_Error
              (Error,
               Content_Changed,
               "load content",
               "worktree content changed after capture");
         elsif Success (Error)
           and then Require_Span_Coordinates
           and then not Stored.Spans.Is_Empty
           and then not Same_Lines
                          (Object_Format (Changes.Repo),
                           Stored.Worktree_Fingerprint,
                           Stored.Compared_Worktree_Blob,
                           Content)
         then
            Content := Null_Unbounded_String;
            Set_Error
              (Error,
               Unsupported_Delta,
               "load changed lines",
               "Git compared different bytes for "
               & To_String (Stored.New_Path)
               & "; inspect the index or a revision for filtered content");
         end if;
      elsif Which = New_Side and then Stored.New_Object_Present then
         Args :=
           [To_Unbounded_String ("cat-file"),
            To_Unbounded_String ("blob"),
            Stored.New_Object];
         Git_Changes.Backends.Run_Git
           (Root_Path (Changes.Repo),
            Args,
            Changes.Limits.Max_Content_Bytes,
            "load new content",
            Content,
            Error);
      else
         Set_Error
           (Error,
            Content_Unavailable,
            "load content",
            "the selected side has no available content");
      end if;
   end Load;

end Git_Changes.Contents;
