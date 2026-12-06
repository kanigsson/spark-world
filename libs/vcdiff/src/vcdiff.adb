with VCDIFF.Default_Table;
with Suffixes.Arrays;
with VCDIFF.Matching;
with VCDIFF.Windows; use VCDIFF.Windows;

package body VCDIFF
  with SPARK_Mode
is
   Empty_Window : constant String (1 .. 7) :=
     [Character'Val (0), Character'Val (5), others => Character'Val (0)];
   function Bytes_Of (Source, W : String; C : Chunk) return String
   is (if C.Op = Literal
       then W (W'First + C.Offset .. W'First - 1 + C.Offset + C.Size)
       else
         Source
           (Source'First + C.Offset .. Source'First - 1 + C.Offset + C.Size))
   with
     Pre  =>
       Image_OK (Source) and Safe (W) and Fits (C, Source'Length, W'Length),
     Post => Bytes_Of'Result'Length = C.Size;
   function Join (Head : String; Tail : Interpretation) return Interpretation
   with
     Ghost,
     Pre  => Head'Length <= Max_Data and Safe (Head) and Tail.Size <= Max_Data,
     Post =>
       Join'Result.Size <= Max_Data
       and then (if Tail.Known and then Head'Length <= Max_Data - Tail.Size
                 then
                   Join'Result.Known
                   and then Join'Result.Size = Head'Length + Tail.Size
                   and then Join'Result.Bytes = Head & Tail.Bytes
                 else Join'Result = (0, False, ""))
   is
   begin
      if not Tail.Known or else Head'Length > Max_Data - Tail.Size then
         return (0, False, "");
      end if;
      return (Head'Length + Tail.Size, True, Head & Tail.Bytes);
   end Join;

   function Meaning (Source, Windows : String) return Interpretation
   is (if Windows'Length = 0 or else Windows = Empty_Window
       then (0, True, "")
       else
         (declare
            C : constant Chunk := Scan (Source'Length, Windows);
          begin
            (if C.Op = Other
             then (0, False, "")
             else
               Join
                 (Bytes_Of (Source, Windows, C),
                  Meaning
                    (Source,
                     Windows (Windows'First + C.Width .. Windows'Last))))));

   --  One unfolding of the recursive model, with the two slices exposed
   --  separately so callers can reason about their current output prefix.
   procedure Unfold (Source, W : String; C : Chunk)
   with
     Ghost,
     Pre  =>
       Image_OK (Source)
       and then Safe (W)
       and then W /= Empty_Window
       and then C = Scan (Source'Length, W)
       and then C.Op /= Other,
     Post =>
       (declare
          All_Bytes : constant Interpretation := Meaning (Source, W);
          Tail      : constant Interpretation :=
            Meaning (Source, W (W'First + C.Width .. W'Last));
        begin
          All_Bytes.Known = (Tail.Known and C.Size <= Max_Data - Tail.Size)
          and then (if All_Bytes.Known
                    then
                      All_Bytes.Size = C.Size + Tail.Size
                      and then All_Bytes.Bytes (1 .. C.Size)
                               = Bytes_Of (Source, W, C)
                      and then All_Bytes.Bytes (C.Size + 1 .. All_Bytes.Size)
                               = Tail.Bytes
                    else All_Bytes.Size = 0))
   is
   begin
      null;
   end Unfold;

   procedure Glue (A, B : String; Cut : Natural)
   with
     Ghost,
     Pre  =>
       Safe (A)
       and then Safe (B)
       and then A'Length = B'Length
       and then Cut <= A'Length
       and then A (A'First .. A'First - 1 + Cut)
                = B (B'First .. B'First - 1 + Cut)
       and then A (A'First + Cut .. A'Last) = B (B'First + Cut .. B'Last),
     Post => A = B
   is
   begin
      null;
   end Glue;

   procedure Equal_Slice (A, B : String; Offset, N : Natural)
   with
     Ghost,
     Pre  =>
       Safe (A)
       and then Safe (B)
       and then A = B
       and then Offset <= A'Length
       and then N <= A'Length - Offset,
     Post =>
       A (A'First + Offset .. A'First - 1 + Offset + N)
       = B (B'First + Offset .. B'First - 1 + Offset + N)
   is
   begin
      null;
   end Equal_Slice;

   procedure Glue_Output (Full : Interpretation; T : String; Used, N : Natural)
   with
     Ghost,
     Pre  =>
       Safe (T)
       and then Full.Size <= Max_Data
       and then Used <= T'Length
       and then N <= T'Length - Used
       and then (if Full.Known and Full.Size <= T'Length
                 then
                   Used + N <= Full.Size
                   and then T (T'First .. T'First - 1 + Used)
                            = Full.Bytes (1 .. Used)
                   and then T (T'First + Used .. T'First - 1 + Used + N)
                            = Full.Bytes (Used + 1 .. Used + N)),
     Post =>
       (if Full.Known and Full.Size <= T'Length
        then
          T (T'First .. T'First - 1 + Used + N) = Full.Bytes (1 .. Used + N))
   is
   begin
      if Full.Known and Full.Size <= T'Length then
         Glue
           (T (T'First .. T'First - 1 + Used + N),
            Full.Bytes (1 .. Used + N),
            Used);
      end if;
   end Glue_Output;

   procedure Same_Meaning (Source, A, B : String)
   with
     Ghost,
     Pre                =>
       Image_OK (Source)
       and Safe (A)
       and Safe (B)
       and A'First = B'First
       and A = B,
     Post               => Meaning (Source, A) = Meaning (Source, B),
     Subprogram_Variant => (Decreases => A'Length)
   is
      C : constant Chunk := Scan (Source'Length, A);
   begin
      Lemma_Same_Scan (Source'Length, A, B);
      if A'Length > 0 and A /= Empty_Window and C.Op /= Other then
         Unfold (Source, A, C);
         Unfold (Source, B, C);
         Same_Meaning
           (Source,
            A (A'First + C.Width .. A'Last),
            B (B'First + C.Width .. B'Last));
         pragma Assert (Bytes_Of (Source, A, C) = Bytes_Of (Source, B, C));
         if Meaning (Source, A).Known then
            Glue
              (Meaning (Source, A).Bytes, Meaning (Source, B).Bytes, C.Size);
         end if;
      end if;
   end Same_Meaning;

   procedure Transfer (Source, Before, After, Expected : String)
   with
     Ghost,
     Pre  =>
       Image_OK (Source)
       and then Safe (Before)
       and then Safe (After)
       and then Before'First = After'First
       and then Before = After
       and then Meaning (Source, Before).Known
       and then Meaning (Source, Before).Bytes = Expected,
     Post =>
       Meaning (Source, After).Known
       and then Meaning (Source, After).Bytes = Expected
   is
   begin
      Same_Meaning (Source, Before, After);
   end Transfer;

   procedure Put (Buffer : in out String; Pos : Positive; Data : String)
   with
     Pre  =>
       Safe (Buffer)
       and then Pos >= Buffer'First
       and then Pos <= Buffer'Last + 1
       and then Data'Length <= Buffer'Last - Pos + 1,
     Post =>
       Buffer (Pos .. Pos - 1 + Data'Length) = Data
       and Buffer (Buffer'First .. Pos - 1)
           = Buffer'Old (Buffer'First .. Pos - 1)
       and Buffer (Pos + Data'Length .. Buffer'Last)
           = Buffer'Old (Pos + Data'Length .. Buffer'Last)
   is
   begin
      Buffer (Pos .. Pos - 1 + Data'Length) := Data;
   end Put;

   function Width (N : Count; Copy : Boolean; Offset : Natural) return Positive
   is (if Copy
       then Copy_Window (N, Offset)'Length
       else Add_Head (N)'Length + N + Add_Tail (N)'Length)
   with Pre => Offset <= Max_Data;

   procedure Compose (Source, W, Text : String; C : Chunk)
   with
     Ghost,
     Pre  =>
       Image_OK (Source)
       and then Safe (W)
       and then Image_OK (Text)
       and then C = Scan (Source'Length, W)
       and then C.Op /= Other
       and then C.Size <= Text'Length
       and then Bytes_Of (Source, W, C)
                = Text (Text'First .. Text'First - 1 + C.Size)
       and then Meaning (Source, W (W'First + C.Width .. W'Last)).Known
       and then Meaning (Source, W (W'First + C.Width .. W'Last)).Bytes
                = Text (Text'First + C.Size .. Text'Last),
     Post =>
       Meaning (Source, W).Known and then Meaning (Source, W).Bytes = Text
   is
   begin
      Unfold (Source, W, C);
      pragma Assert (Meaning (Source, W).Size = Text'Length);
      Glue (Meaning (Source, W).Bytes, Text, C.Size);
   end Compose;

   --  Place one instruction window immediately before a verified suffix.
   procedure Prepend
     (Source, Text : String;
      N            : Count;
      Copy         : Boolean;
      Offset       : Natural;
      Buffer       : in out String;
      Cursor       : in out Positive)
   with
     Pre  =>
       Image_OK (Source)
       and then Image_OK (Text)
       and then N <= Text'Length
       and then Offset <= Max_Data
       and then (if Copy
                 then
                   Offset <= Source'Length - N
                   and then Source
                              (Source'First
                               + Offset
                               .. Source'First - 1 + Offset + N)
                            = Text (Text'First .. Text'First - 1 + N))
       and then Safe (Buffer)
       and then Cursor in Buffer'First .. Buffer'Last + 1
       and then Width (N, Copy, Offset) <= Cursor - Buffer'First
       and then Meaning (Source, Buffer (Cursor .. Buffer'Last)).Known
       and then Meaning (Source, Buffer (Cursor .. Buffer'Last)).Bytes
                = Text (Text'First + N .. Text'Last),
     Post =>
       Cursor = Cursor'Old - Width (N, Copy, Offset)
       and then Meaning (Source, Buffer (Cursor .. Buffer'Last)).Known
       and then Meaning (Source, Buffer (Cursor .. Buffer'Last)).Bytes = Text
   is
      Last     : constant Positive := Cursor;
      Old_Tail : constant String := Buffer (Cursor .. Buffer'Last)
      with Ghost;
      Data     : String renames Text (Text'First .. Text'First - 1 + N);
   begin
      Transfer
        (Source,
         Buffer (Cursor .. Buffer'Last),
         Old_Tail,
         Text (Text'First + N .. Text'Last));
      Cursor := Cursor - Width (N, Copy, Offset);
      if Copy then
         Buffer (Cursor .. Last - 1) := Copy_Window (N, Offset);
         Lemma_Copy (Buffer (Cursor .. Buffer'Last), N, Offset, Source'Length);
      else
         Write_Literal (Data, Buffer (Cursor .. Last - 1));
         Lemma_Literal (Buffer (Cursor .. Buffer'Last), N, Source'Length);
      end if;
      pragma Assert (Buffer (Last .. Buffer'Last) = Old_Tail);
      declare
         Start : constant Positive := Cursor;
         W     : String renames Buffer (Start .. Buffer'Last);
         C     : constant Chunk := Scan (Source'Length, W)
         with Ghost;
      begin
         pragma
           Assert (C.Width = Last - Cursor and C.Size = N and C.Op /= Other);
         if Copy then
            pragma Assert (C.Op = Source_Copy and C.Offset = Offset);
            pragma
              Assert
                (Bytes_Of (Source, W, C)
                   = Source
                       (Source'First
                        + Offset
                        .. Source'First - 1 + Offset + N));
         else
            pragma Assert (C.Op = Literal and C.Offset = Add_Head (N)'Length);
            pragma
              Assert
                (Buffer (Cursor + C.Offset .. Cursor - 1 + C.Offset + N)
                   = Data);
            pragma
              Assert (W (Start + C.Offset .. Start - 1 + C.Offset + N) = Data);
         end if;
         pragma Assert (Bytes_Of (Source, W, C) = Data);
         Transfer
           (Source,
            Old_Tail,
            W (W'First + C.Width .. W'Last),
            Text (Text'First + C.Size .. Text'Last));
         Compose (Source, W, Text, C);
      end;
   end Prepend;

   procedure Finish
     (Source, Text : String;
      Buffer       : in out String;
      Cursor       : Positive;
      First        : out Positive)
   with
     Pre  =>
       Image_OK (Source)
       and then Safe (Buffer)
       and then Cursor in Buffer'First + 5 .. Buffer'Last + 1
       and then Meaning (Source, Buffer (Cursor .. Buffer'Last)).Known
       and then Meaning (Source, Buffer (Cursor .. Buffer'Last)).Bytes = Text,
     Post =>
       First in Buffer'Range
       and then Header (Buffer (First .. Buffer'Last))
       and then Meaning (Source, Buffer (First + 5 .. Buffer'Last)).Known
       and then Meaning (Source, Buffer (First + 5 .. Buffer'Last)).Bytes
                = Text
   is
      Before : constant String := Buffer (Cursor .. Buffer'Last)
      with Ghost;
   begin
      Same_Meaning (Source, Buffer (Cursor .. Buffer'Last), Before);
      First := Cursor - 5;
      Put (Buffer, First, Magic);
      Same_Meaning (Source, Before, Buffer (Cursor .. Buffer'Last));
   end Finish;

   procedure Make_Patch_Indexed
     (Source, Target : String;
      SA             : Suffixes.Arrays.Positions;
      Buffer         : in out String;
      First          : out Positive)
   is
      Last   : Natural := Target'Last;
      Cursor : Positive := Buffer'Last + 1;
      M      : Matching.Match;
   begin
      if Target'Length = 0 then
         First := Cursor - Magic'Length - Empty_Window'Length;
         Buffer (First .. Buffer'Last) := Magic & Empty_Window;
         pragma Assert (Buffer (First + 5 .. Buffer'Last) = Empty_Window);
         return;
      end if;
      while Last >= Target'First loop
         pragma Loop_Invariant (Last in Target'First - 1 .. Target'Last);
         pragma Loop_Invariant (Cursor in Buffer'First .. Buffer'Last + 1);
         pragma
           Loop_Invariant
             (Cursor - Buffer'First
                >= 4
                   * (Last - Target'First + 1)
                   + (if Last >= Target'First then 32 else 5));
         pragma
           Loop_Invariant
             (Meaning (Source, Buffer (Cursor .. Buffer'Last)).Known);
         pragma
           Loop_Invariant
             (Meaning (Source, Buffer (Cursor .. Buffer'Last)).Bytes
                = Target (Last + 1 .. Target'Last));
         pragma Loop_Variant (Decreases => Last);
         M := Matching.Ending_At (Source, Target, SA, Last);
         declare
            End_Pos : constant Positive := Last;
            N       : Count;
         begin
            if M.Length > 0 then
               N := M.Length;
            else
               --  Coalesce adjacent literal bytes. At a match boundary the
               --  next outer iteration emits the copy.
               if SA'Length = 0 then
                  Last := Target'First;
               end if;
               while Last > Target'First loop
                  pragma Loop_Invariant (Last in Target'First .. End_Pos);
                  pragma Loop_Variant (Decreases => Last);
                  exit when
                    End_Pos - Last + 1 >= 8
                    and then Matching.Ending_At (Source, Target, SA, Last - 1)
                               .Length
                             > 0;
                  Last := Last - 1;
               end loop;
               N := End_Pos - Last + 1;
            end if;
            Prepend
              (Source,
               Target (End_Pos - N + 1 .. Target'Last),
               N,
               M.Length > 0,
               M.Offset,
               Buffer,
               Cursor);
            Last := End_Pos - N;
         end;
      end loop;
      pragma Assert (Last = Target'First - 1);
      pragma
        Assert
          (Meaning (Source, Buffer (Cursor .. Buffer'Last)).Bytes = Target);
      Finish (Source, Target, Buffer, Cursor, First);
   end Make_Patch_Indexed;

   procedure Make_Patch
     (Source, Target : String; Buffer : in out String; First : out Positive)
   is
      SA : constant Suffixes.Arrays.Positions :=
        (if Source'Length < Matching.Anchor or Target'Length < Matching.Anchor
         then []
         else Suffixes.Arrays.Suffix_Array (Source));
   begin
      Make_Patch_Indexed (Source, Target, SA, Buffer, First);
   end Make_Patch;

   procedure Split_Output
     (Full, Current  : Interpretation;
      Source, W      : String;
      C              : Chunk;
      Used, Capacity : Natural)
   with
     Ghost,
     Pre  =>
       Image_OK (Source)
       and then Safe (W)
       and then W /= Empty_Window
       and then C = Scan (Source'Length, W)
       and then C.Op /= Other
       and then Current = Meaning (Source, W)
       and then Full.Size <= Max_Data
       and then (if Full.Known and Full.Size <= Capacity
                 then
                   Current.Known
                   and then Used <= Full.Size
                   and then Current.Bytes
                            = Full.Bytes (Used + 1 .. Full.Size)),
     Post =>
       (if Full.Known and Full.Size <= Capacity
        then
          (declare
             Tail : constant Interpretation :=
               Meaning (Source, W (W'First + C.Width .. W'Last));
           begin
             Tail.Known
             and then C.Size <= Full.Size - Used
             and then Full.Bytes (Used + 1 .. Used + C.Size)
                      = Bytes_Of (Source, W, C)
             and then Tail.Bytes
                      = Full.Bytes (Used + C.Size + 1 .. Full.Size)))
   is
   begin
      Unfold (Source, W, C);
      if Full.Known and Full.Size <= Capacity then
         Equal_Slice
           (Current.Bytes, Full.Bytes (Used + 1 .. Full.Size), 0, C.Size);
         Equal_Slice
           (Current.Bytes,
            Full.Bytes (Used + 1 .. Full.Size),
            C.Size,
            Current.Size - C.Size);
      end if;
   end Split_Output;

   procedure Apply
     (Source, Patch : String;
      Target        : in out String;
      Used          : out Natural;
      Result        : out Status)
   is
      Pos : Positive := Patch'First;
   begin
      Used := 0;
      Result := Invalid_Patch;
      if not Header (Patch) then
         if Patch'Length >= 5
           and then Patch (Patch'First .. Patch'First + 2) = Magic (1 .. 3)
         then
            Result := Unsupported;
         end if;
         return;
      end if;
      Pos := Pos + 5;
      declare
         Full : constant Interpretation :=
           Meaning (Source, Patch (Pos .. Patch'Last))
         with Ghost;
      begin
         loop
            pragma
              Loop_Invariant
                (Pos in Patch'First + 5 .. Patch'Last + 1
                   and Used <= Target'Length);
            pragma
              Loop_Invariant
                (if Full.Known and Full.Size <= Target'Length
                   then
                     (declare
                        Tail : constant Interpretation :=
                          Meaning (Source, Patch (Pos .. Patch'Last));
                      begin
                        Tail.Known
                        and then Used + Tail.Size = Full.Size
                        and then Target
                                   (Target'First .. Target'First - 1 + Used)
                                 = Full.Bytes (1 .. Used)
                        and then Tail.Bytes
                                 = Full.Bytes (Used + 1 .. Full.Size)));
            pragma Loop_Variant (Increases => Pos);
            exit when Pos > Patch'Last;
            declare
               Window_Start : constant Positive := Pos;
               W            : String renames
                 Patch (Window_Start .. Patch'Last);
               C            : constant Chunk := Scan (Source'Length, W);
            begin
               if W = Empty_Window then
                  pragma
                    Assert
                      (if Full.Known and Full.Size <= Target'Length
                         then Used = Full.Size);
                  Result := Success;
                  return;
               elsif C.Op = Other then
                  pragma Assert (not Full.Known or Full.Size > Target'Length);
                  declare
                     Width : Natural;
                  begin
                     Default_Table.Decode
                       (Source, W, Target, Used, Width, Result);
                     if Result /= Success then
                        return;
                     end if;
                     Pos := Pos + Width;
                  end;
               else
                  Split_Output
                    (Full,
                     Meaning (Source, W),
                     Source,
                     W,
                     C,
                     Used,
                     Target'Length);
                  if C.Size > Target'Length - Used then
                     Result := Output_Too_Small;
                     return;
                  end if;
                  Put (Target, Target'First + Used, Bytes_Of (Source, W, C));
                  Glue_Output (Full, Target, Used, C.Size);
                  Used := Used + C.Size;
                  Pos := Pos + C.Width;
               end if;
            end;
         end loop;
         pragma
           Assert
             (if Full.Known and Full.Size <= Target'Length
                then
                  Used = Full.Size
                  and Target (Target'First .. Target'First - 1 + Used)
                      = Full.Bytes);
      end;
      Result := Success;
   end Apply;
end VCDIFF;
