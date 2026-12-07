with Ada.Unchecked_Deallocation;

package body Tui.Text
  with SPARK_Mode => On
is

   ---------------
   -- To_Buffer --
   ---------------

   function To_Buffer (Item : String) return Buffer is
   begin
      return Result : Buffer (1 .. Item'Length) := (others => 0) do
         for I in Item'Range loop
            Result (1 + (I - Item'First)) := Byte (Character'Pos (Item (I)));

            pragma
              Loop_Invariant
                (for all J in 1 .. 1 + (I - Item'First) =>
                   Result (J)
                   = Byte (Character'Pos (Item (Item'First + (J - 1)))));
         end loop;
      end return;
   end To_Buffer;

   procedure To_Buffer (Item : String; Result : out Buffer) is
   begin
      Result := (others => 0);
      for I in Result'Range loop
         Result (I) := Byte (Character'Pos (Item (Item'First + (I - 1))));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Result (J)
                = Byte (Character'Pos (Item (Item'First + (J - 1)))));
      end loop;
   end To_Buffer;

   ---------------
   -- To_String --
   ---------------

   function To_String (Item : Buffer) return String is
   begin
      return Result : String (1 .. Item'Length) := (others => ' ') do
         for I in Item'Range loop
            Result (1 + (I - Item'First)) :=
              Character'Val (Integer (Item (I)));

            pragma
              Loop_Invariant
                (for all J in 1 .. 1 + (I - Item'First) =>
                   Result (J)
                   = Character'Val (Integer (Item (Item'First + (J - 1)))));
         end loop;
      end return;
   end To_String;

   ----------
   -- Line --
   ----------

   function Line (Idx : Index; Buf : Buffer; N : Line_Number) return Buffer is
      S : constant Span := Idx.Spans (N);
   begin
      --  Start + Length <= Scanned + 1 <= Buf'Last + 1 (predicate + precond),
      --  so the high bound is at most Buf'Last; an empty line yields a null
      --  slice (Start .. Start - 1).
      return Buf (S.Start .. S.Start + S.Length - 1);
   end Line;

   procedure Same_Prefix
     (A, B : Index; Buf : Buffer; N : Line_Total; Stop : Byte_Count)
   with
     Ghost,
     Pre                =>
       N <= A.Count
       and then N <= B.Count
       and then (for all I in 1 .. N => A.Spans (I) = B.Spans (I)),
     Post               => Prefix (A, Buf, N, Stop) = Prefix (B, Buf, N, Stop),
     Subprogram_Variant => (Decreases => N)
   is
   begin
      if N > 0 then
         Same_Prefix (A, B, Buf, N - 1, A.Spans (N).Start - 1);
      end if;
   end Same_Prefix;

   procedure Mark_Truncated (Idx : in out Index; Buf : Buffer)
   with
     Post =>
       Idx.Count = Idx.Count'Old
       and then Idx.Scanned = Idx.Scanned'Old
       and then Idx.Truncated
       and then Correct (Idx, Buf) = Correct (Idx'Old, Buf)
   is
      Saved : constant Index := Idx
      with Ghost;
   begin
      Idx.Truncated := True;
      Same_Prefix (Saved, Idx, Buf, Saved.Count, Saved.Scanned);
   end Mark_Truncated;

   --  A line record is appended in an order that keeps the index predicate true
   --  after every single statement: write the new span at the as-yet-unindexed
   --  slot Count+1, then advance Scanned, then bump Count to admit it. (A
   --  whole-record assignment would copy the entire Spans array per line.)
   procedure Append
     (Idx    : in out Index;
      Start  : Byte_Index;
      Length : Byte_Count;
      Upto   : Byte_Count;
      Buf    : Buffer)
   with
     Pre  =>
       Idx.Count < Idx.Capacity
       and then Start + Length <= Upto + 1
       and then Upto >= Idx.Scanned,
     Post =>
       Idx.Count = Idx.Count'Old + 1
       and then Idx.Scanned = Upto
       and then Idx.Truncated = Idx.Truncated'Old
       and then (for all I in 1 .. Idx.Count'Old =>
                   Idx.Spans (I) = Idx.Spans'Old (I))
       and then (if Correct (Idx'Old, Buf)
                   and then Start = Idx.Scanned'Old + 1
                   and then Valid_Line (Buf, (Start, Length), Upto)
                 then Correct (Idx, Buf));
   procedure Append
     (Idx    : in out Index;
      Start  : Byte_Index;
      Length : Byte_Count;
      Upto   : Byte_Count;
      Buf    : Buffer)
   is
      Saved : constant Index := Idx
      with Ghost;
   begin
      Idx.Spans (Idx.Count + 1) := (Start => Start, Length => Length);
      Idx.Scanned := Upto;
      Idx.Count := Idx.Count + 1;
      Same_Prefix (Saved, Idx, Buf, Saved.Count, Saved.Scanned);
   end Append;

   ----------
   -- Scan --
   ----------

   procedure Scan (Idx : in out Index; Buf : Buffer) is
      Was_Truncated : constant Boolean := Idx.Truncated
      with Ghost;
      Line_Start    : Start_Range;
      Was_Correct   : constant Boolean := Correct (Idx, Buf)
      with Ghost;
   begin
      if Idx.Scanned >= Buf'Last then
         return;                          --  nothing new to scan

      end if;

      Line_Start :=
        Idx.Scanned + 1;      --  invariant: = Idx.Scanned + 1 throughout

      for P in Byte_Index range Idx.Scanned + 1 .. Buf'Last loop

         if Buf (P) = LF then
            if Idx.Count = Idx.Capacity then
               Mark_Truncated (Idx, Buf);
               return;                     --  out of room; keep cursor put

            end if;

            declare
               CE : Byte_Count := P - 1;   --  last content byte (before LF)
            begin
               if CE >= Line_Start and then Buf (CE) = CR then
                  CE := CE - 1;            --  strip a CRLF's CR

               end if;
               --  CE + 1 >= Line_Start here, so the length is non-negative.
               Append
                 (Idx,
                  Start  => Line_Start,
                  Length => (CE + 1) - Line_Start,
                  Upto   => P,
                  Buf    => Buf);
            end;

            Line_Start := P + 1;           --  next line begins after the LF

         end if;

         pragma Loop_Invariant (Idx.Truncated = Was_Truncated);
         pragma Loop_Invariant (if Was_Correct then Correct (Idx, Buf));
         pragma
           Loop_Invariant (for all Q in Idx.Scanned + 1 .. P => Buf (Q) /= LF);
         pragma Loop_Invariant (Idx.Count <= Idx.Capacity);
         pragma Loop_Invariant (Idx.Scanned <= P);
         pragma Loop_Invariant (Line_Start = Idx.Scanned + 1);
         pragma
           Loop_Invariant
             (for all I in 1 .. Idx.Count =>
                Idx.Spans (I).Start + Idx.Spans (I).Length <= Idx.Scanned + 1);
      end loop;
   end Scan;

   ----------
   -- Seal --
   ----------

   procedure Seal (Idx : in out Index; Buf : Buffer) is
   begin
      if Idx.Scanned >= Buf'Last then
         return;                          --  no pending tail

      end if;
      if Idx.Count = Idx.Capacity then
         Mark_Truncated (Idx, Buf);
         return;
      end if;

      --  Pending tail is Buf (Scanned + 1 .. Buf'Last), recorded verbatim.
      Append
        (Idx,
         Start  => Idx.Scanned + 1,
         Length => (Buf'Last + 1) - (Idx.Scanned + 1),
         Upto   => Buf'Last,
         Buf    => Buf);
   end Seal;

   ------------------
   -- New_Document --
   ------------------

   --  Build the line index over a freshly-filled Document. Bytes'First = 1 and
   --  Scanned_Bytes (Idx) <= Size = Bytes'Last hold from the predicate, so
   --  Scan's/Seal's preconditions are met; their postconditions re-establish
   --  the predicate on the way out.
   procedure Build (Idx : out Index; Buf : Buffer) is
   begin
      Idx :=
        (Capacity  => Idx.Capacity,
         Spans     => (others => (1, 0)),
         Count     => 0,
         Scanned   => 0,
         Truncated => False);
      Scan (Idx, Buf);
      Seal (Idx, Buf);
   end Build;

   procedure Index_All (D : in out Document)
   with
     Global => null,
     Post   =>
       D.Bytes = D.Bytes'Old
       and then Correct (D.Idx, D.Bytes)
       and then (if not Truncated (D.Idx) then Scanned_Bytes (D.Idx) = D.Size)
   is
   begin
      Build (D.Idx, D.Bytes);
   end Index_All;

   procedure Dealloc is new Ada.Unchecked_Deallocation (Document, Doc_Ref);

   function New_Document (Content : Buffer) return Doc_Ref is
      Lines : Byte_Count :=
        0;   --  newline count; <= bytes seen, so <= Max_Bytes
   begin
      --  Size the index from the line count (newlines + 1), capped.
      for I in Content'Range loop
         if Content (I) = LF then
            Lines := Lines + 1;
         end if;
         pragma Loop_Invariant (Lines <= I - Content'First + 1);
      end loop;
      Lines := Natural'Min (Lines + 1, Max_Lines);

      --  Allocate fully initialised (SPARK forbids an uninitialised allocator):
      --  the buffer is filled from Content directly -- the one content copy, no
      --  prior zeroing -- and the index starts empty, then Index_All scans it.
      return
         R : constant Doc_Ref :=
           new Document'
             (Size     => Content'Length,
              Capacity => Line_Total (Lines),
              Bytes    => Content,
              Idx      =>
                (Capacity  => Line_Total (Lines),
                 Spans     => (others => (Start => 1, Length => 0)),
                 Count     => 0,
                 Scanned   => 0,
                 Truncated => False))
      do
         Index_All (R.all);
      end return;
   end New_Document;

   ----------
   -- Free --
   ----------

   procedure Free (R : in out Doc_Ref) is
   begin
      Dealloc (R);
   end Free;

end Tui.Text;
