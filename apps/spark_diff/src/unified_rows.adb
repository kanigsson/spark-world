package body Unified_Rows
  with SPARK_Mode
is
   function Index (Text : String) return Boundaries is
   begin
      return Ends : Boundaries (0 .. Line_Count (Text)) do
         Split (Text, Ends);
      end return;
   end Index;

   procedure Preserve
     (Before, After, Text : String;
      Ends                : Boundaries;
      Prefix              : Tag;
      Count, Limit        : Natural)
   with
     Ghost,
     Pre  =>
       File_OK (Text)
       and then Indexed (Text, Ends)
       and then Count <= Ends'Last
       and then Before'First >= 1
       and then Before'Last <= Max_Input
       and then Before'First = After'First
       and then Before'Last = After'Last
       and then Limit <= Before'Length
       and then (for all K in Before'First .. Before'First - 1 + Limit =>
                   Before (K) = After (K))
       and then (for all J in 1 .. Count =>
                   Wire_End (Text, Ends, J) <= Limit
                   and then Has_Row (Before, Text, Ends, Prefix, J)),
     Post =>
       (for all J in 1 .. Count => Has_Row (After, Text, Ends, Prefix, J))
   is
   begin
      for J in 1 .. Count loop
         declare
            X : constant Natural :=
              Before'First + Wire_End (Text, Ends, J - 1);
            Y : constant Natural :=
              Before'First - 1 + Wire_End (Text, Ends, J);
         begin
            for K in X .. Y loop
               pragma Assert (Before (K) = After (K));
               pragma
                 Loop_Invariant
                   (for all L in X .. K => Before (L) = After (L));
            end loop;
            pragma Assert (Before (X .. Y) = After (X .. Y));
            pragma Assert (Has_Row (Before, Text, Ends, Prefix, J));
         end;
         pragma
           Loop_Invariant
             (for all K in 1 .. J => Has_Row (After, Text, Ends, Prefix, K));
      end loop;
   end Preserve;

   procedure Nul_Free (Prefix : Tag; Line, Bytes : String)
   with
     Ghost,
     Pre  =>
       Line'Length <= Max_File
       and then (for all C of Line => C /= ASCII.NUL)
       and then Bytes'First = 1
       and then Bytes = Record_Image (Prefix, Line),
     Post => (for all C of Bytes => C /= ASCII.NUL)
   is
   begin
      for I in Bytes'Range loop
         if I in 2 .. Line'Length + 1 then
            pragma Assert (Bytes (I) = Line (Line'First + (I - 2)));
         elsif I > Line'Length + 2 then
            pragma Assert (Bytes (I) = Marker (I - Line'Length - 2));
         end if;
         pragma Loop_Invariant (for all J in 1 .. I => Bytes (J) /= ASCII.NUL);
      end loop;
   end Nul_Free;

   procedure Read_Row
     (Wire, Text : String;
      Ends       : Boundaries;
      Prefix     : Tag;
      Base, Tail : Natural;
      I          : Positive)
   is
      Part  : String renames Wire (Base + 1 .. Tail);
      First : constant Natural := Base + Wire_End (Text, Ends, I - 1) + 1;
      Last  : constant Natural := Base + Wire_End (Text, Ends, I);
      Bytes : constant String := Record_Image (Prefix, Row (Text, Ends, I));
   begin
      pragma Assert (Has_Row (Part, Text, Ends, Prefix, I));
      pragma Assert (Part (First .. Last) = Bytes);
      pragma Assert (Wire (First .. Last) = Bytes);
      pragma Assert (Wire (First) = Bytes (1));
      pragma
        Assert
          (Wire (First .. Last) = Record_Image (Prefix, Row (Text, Ends, I)));
      pragma
        Assert_And_Cut
          (First in 1 .. Last
             and then Last <= Tail
             and then Wire (First) = Prefix
             and then Wire (First .. Last)
                      = Record_Image (Prefix, Row (Text, Ends, I)));
   end Read_Row;

   procedure Write
     (Text : String; Ends : Boundaries; Prefix : Tag; Output : out String)
   is
      Base : constant Natural := Output'First - 1;
   begin
      Output := [others => ' '];
      for I in 1 .. Ends'Last loop
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                Wire_End (Text, Ends, J) <= Output'Length
                and then Has_Row (Output, Text, Ends, Prefix, J));
         pragma Loop_Invariant (for all C of Output => C /= ASCII.NUL);
         pragma
           Loop_Invariant
             (for all J in 0 .. I - 1 =>
                Wire_End (Text, Ends, J) <= Wire_End (Text, Ends, I - 1));
         declare
            Saved : constant String := Output
            with Ghost;
            A     : constant Natural := Wire_End (Text, Ends, I - 1);
            B     : constant Natural := Wire_End (Text, Ends, I);
            Line  : constant String := Row (Text, Ends, I);
            Bytes : constant String := Record_Image (Prefix, Line);
         begin
            pragma Assert (B = A + Bytes'Length);
            pragma
              Assert (for all J in 0 .. I => Wire_End (Text, Ends, J) <= B);
            Output (Base + A + 1 .. Base + B) := Bytes;
            Nul_Free (Prefix, Line, Bytes);
            pragma Assert (for all C of Output => C /= ASCII.NUL);
            Preserve (Saved, Output, Text, Ends, Prefix, I - 1, A);
            pragma Assert (Has_Row (Output, Text, Ends, Prefix, I));
         end;
      end loop;
   end Write;
end Unified_Rows;
